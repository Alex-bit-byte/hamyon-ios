import CryptoKit
import Foundation
import Testing
@testable import Hamyon

/// Google as the app sees it: sign-in, the hidden folder and its refusals, answered from memory instead of the network.
nonisolated private final class FakeGoogle: @unchecked Sendable {
    struct File { var id: String; var name: String; var created: String; var properties: [String: String]; var data: Data }

    private let lock = NSRecursiveLock()
    private(set) var files: [File] = []
    private(set) var requests: [String] = []
    private var made = 0
    private var goodTokens: Set<String> = []
    var challenge = ""
    var grantedScope = GoogleAccount.scope
    var person = "me"
    var refreshWorks = true
    /// The answer to every request to the Drive, instead of the real one.
    var refusal: (Int, String)?
    var pageSize = 1000
    /// Runs once right before the next file is created, as if another device got in first.
    var beforeCreate: (() -> Void)?

    func names() -> [String] { lock.withLock { files.map(\.name).sorted() } }
    func expireTokens() { lock.withLock { goodTokens = [] } }

    func answer(_ request: URLRequest, _ body: Data) -> (Int, Data) {
        // Not under the lock: the other device needs answers too.
        if request.url?.path.hasPrefix("/upload/") == true, let action = lock.withLock({ defer { beforeCreate = nil }; return beforeCreate }) { action() }
        return lock.withLock {
            let url = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            func query(_ name: String) -> String? { url.queryItems?.first { $0.name == name }?.value }
            requests.append((request.httpMethod ?? "GET") + " " + url.path)
            if url.host == "oauth2.googleapis.com" { return token(body) }
            guard let key = request.value(forHTTPHeaderField: "Authorization")?.dropFirst(7), goodTokens.contains(String(key)) else { return (401, Data()) }
            if let refusal { return (refusal.0, Data(#"{"error":{"message":"no","errors":[{"reason":"\#(refusal.1)"}]}}"#.utf8)) }
            if url.path.hasSuffix("/about") { return json(["user": ["permissionId": person, "displayName": person.capitalized, "emailAddress": person + "@gmail.com"]]) }
            if url.path.hasSuffix("/generateIds") { return json(["ids": [newID()], "space": query("space") ?? ""]) }
            if url.path.hasPrefix("/upload/") { return create(body) }
            if url.path == "/drive/v3/files" { return list(query("q") ?? "", Int(query("pageToken") ?? "0") ?? 0) }
            let id = url.path.components(separatedBy: "/").last ?? ""
            guard let index = files.firstIndex(where: { $0.id == id }) else { return (404, Data()) }
            if request.httpMethod == "DELETE" { files.remove(at: index); return (204, Data()) }
            return (200, files[index].data)
        }
    }

    private func newID() -> String { made += 1; return "id\(made)" }
    private func json(_ value: Any) -> (Int, Data) { (200, (try? JSONSerialization.data(withJSONObject: value)) ?? Data()) }

    private func token(_ body: Data) -> (Int, Data) {
        var form = URLComponents()
        form.percentEncodedQuery = String(decoding: body, as: UTF8.self)
        func field(_ name: String) -> String? { form.queryItems?.first { $0.name == name }?.value }
        made += 1
        let key = "access\(made)"
        switch field("grant_type") {
        case "authorization_code":
            guard field("code") == "4/code+1", GoogleAccount.challenge(field("code_verifier") ?? "") == challenge else { return (400, Data(#"{"error":"invalid_grant"}"#.utf8)) }
            goodTokens.insert(key)
            return json(["access_token": key, "expires_in": 3600, "refresh_token": "refresh", "scope": grantedScope])
        default:
            guard refreshWorks, field("refresh_token") == "refresh" else { return (400, Data(#"{"error":"invalid_grant","error_description":"gone"}"#.utf8)) }
            goodTokens.insert(key)
            return json(["access_token": key, "expires_in": 3600])
        }
    }

    private func list(_ query: String, _ start: Int) -> (Int, Data) {
        let wanted = query.components(separatedBy: "'")[1]
        let found = files.filter { query.contains("!=") ? $0.name != wanted : $0.name == wanted }
        let page = found.dropFirst(start).prefix(pageSize)
        var answer: [String: Any] = ["files": page.map { ["id": $0.id, "name": $0.name, "createdTime": $0.created, "appProperties": $0.properties] as [String: Any] }]
        if start + page.count < found.count { answer["nextPageToken"] = String(start + page.count) }
        return json(answer)
    }

    private func create(_ body: Data) -> (Int, Data) {
        let gap = Data("\r\n\r\n".utf8), line = Data("\r\n".utf8)
        let edge = body[..<(body.range(of: line)!.lowerBound)]
        let headStart = body.range(of: gap)!.upperBound
        let headEnd = body.range(of: line + edge, in: headStart..<body.endIndex)!.lowerBound
        let dataStart = body.range(of: gap, in: headEnd..<body.endIndex)!.upperBound
        let dataEnd = body.range(of: line + edge, options: .backwards)!.lowerBound
        let head = try! JSONSerialization.jsonObject(with: body[headStart..<headEnd]) as! [String: Any]
        guard head["parents"] as? [String] == ["appDataFolder"] else { return (400, Data()) }
        let id = head["id"] as? String ?? newID()
        guard !files.contains(where: { $0.id == id }) else { return (409, Data()) }
        made += 1
        files.append(File(id: id, name: head["name"] as! String, created: String(format: "2026-12-29T10:00:%05d.000Z", made),
                          properties: head["appProperties"] as? [String: String] ?? [:], data: Data(body[dataStart..<dataEnd])))
        return json(["id": id])
    }

    // MARK: In place of the network

    nonisolated(unsafe) static var current = FakeGoogle()

    final class Wire: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            var body = Data()
            if let stream = request.httpBodyStream {
                stream.open()
                var buffer = [UInt8](repeating: 0, count: 65_536)
                while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body.append(contentsOf: buffer[..<count]) }
                stream.close()
            }
            // All requests share one loading thread: an answer that waits must not hold it.
            nonisolated(unsafe) let wire = self
            DispatchQueue.global().async {
                let (status, data) = FakeGoogle.current.answer(wire.request, body)
                wire.client?.urlProtocol(wire, didReceive: HTTPURLResponse(url: wire.request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
                wire.client?.urlProtocol(wire, didLoad: data)
                wire.client?.urlProtocolDidFinishLoading(wire)
            }
        }
    }
}

nonisolated private final class MemorySafe: Safe, @unchecked Sendable {
    var data: Data?
    func load() -> Data? { data }
    func save(_ data: Data) throws { self.data = data }
    func remove() { data = nil }
}

@MainActor
@Suite(.serialized)
struct GoogleDriveTests {
    private let google = FakeGoogle()
    private let web: URLSession

    init() {
        FakeGoogle.current = google
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [FakeGoogle.Wire.self]
        web = URLSession(configuration: settings)
    }

    private func account(_ safe: MemorySafe = MemorySafe()) -> GoogleAccount {
        GoogleAccount(clientID: "123-abc.apps.googleusercontent.com", web: web, safe: safe)
    }

    /// The person agrees on Google's page.
    private func agree(_ page: URL, _ scheme: String) -> URL {
        let items = URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems ?? []
        google.challenge = items.first { $0.name == "code_challenge" }?.value ?? ""
        let state = items.first { $0.name == "state" }?.value ?? ""
        return URL(string: "\(scheme):/oauth2redirect?state=\(state)&code=4/code%2B1")!
    }

    private func signedIn() async throws -> GoogleDrive {
        let drive = GoogleDrive(account(), web: web)
        try await drive.signIn(agree)
        return drive
    }

    private func text(_ content: CloudContent) -> String? {
        if case .book(let data, _) = content { return String(decoding: data, as: UTF8.self) }
        return nil
    }

    // MARK: Signing in

    @Test func signingInIsRemembered() async throws {
        let safe = MemorySafe()
        let first = account(safe)
        var asked: URL?
        try await first.signIn { page, scheme in
            asked = page
            #expect(scheme == "com.googleusercontent.apps.123-abc")
            return self.agree(page, scheme)
        }
        let query = try #require(asked?.query())
        #expect(query.contains("code_challenge_method=S256") && query.contains("drive.appdata"))
        #expect(await first.person?.email == "me@gmail.com")
        // After a relaunch nobody is asked again.
        let second = account(safe)
        try await second.signIn { _, _ in Issue.record("asked again"); throw CloudProblem.cancelled }
        #expect(try await second.id() == "me")
        await second.signOut()
        #expect(safe.data == nil)
        await #expect(throws: CloudProblem.noAccount) { try await second.id() }
    }

    @Test func aRefusedOrForeignAnswerDoesNotSignIn() async {
        let me = account()
        await #expect(throws: CloudProblem.self) { try await me.signIn { _, scheme in URL(string: "\(scheme):/oauth2redirect?state=other&code=4/code%2B1")! } }
        await #expect(throws: CloudProblem.cancelled) {
            try await me.signIn { page, scheme in
                URL(string: self.agree(page, scheme).absoluteString.replacingOccurrences(of: "code=", with: "error=access_denied&was="))!
            }
        }
        google.grantedScope = "openid"
        await #expect(throws: CloudProblem.denied) { try await me.signIn(self.agree) }
        #expect(await !me.isSignedIn)
    }

    @Test func anOldKeyIsChangedForANewOne() async throws {
        let drive = try await signedIn()
        google.expireTokens()
        _ = try await drive.write(Data("one".utf8), replacing: nil)
        google.expireTokens()
        google.refreshWorks = false
        await #expect(throws: CloudProblem.noAccount) { try await drive.read(since: nil) }
        // From now on without asking Google.
        await #expect(throws: CloudProblem.noAccount) { try await drive.account() }
        #expect(await drive.person()?.email == "me@gmail.com")
    }

    @Test func refusalsAreToldApart() async throws {
        let drive = try await signedIn()
        for (refusal, problem) in [((403, "storageQuotaExceeded"), CloudProblem.full), ((403, "userRateLimitExceeded"), .busy), ((503, ""), .busy), ((403, "insufficientPermissions"), .noAccount)] {
            google.refusal = refusal
            await #expect(throws: problem) { try await drive.read(since: nil) }
        }
    }

    // MARK: The book

    @Test func theBookIsReadAsWritten() async throws {
        let one = try await signedIn(), two = try await signedIn()
        guard case .empty = try await one.read(since: nil) else { Issue.record("not empty"); return }
        var tag: String?
        for number in 1...6 { tag = try await one.write(Data("\(number)".utf8), replacing: tag) }
        #expect(try await text(two.read(since: nil)) == "6")
        guard case .unchanged = try await two.read(since: tag) else { Issue.record("changed"); return }
        // Old versions do not pile up.
        #expect(google.files.count == 3)
        await #expect(throws: CloudProblem.changed) { try await two.write(Data("x".utf8), replacing: nil) }
    }

    /// Bytes that look like the edge of the request must come through.
    @Test func anyBytesGoThrough() async throws {
        let drive = try await signedIn()
        let data = Data((0..<2000).map { UInt8(truncatingIfNeeded: $0 * 7) }) + Data("\r\n--hamyon\r\n\r\n".utf8)
        _ = try await drive.write(data, replacing: nil)
        guard case .book(let back, _) = try await drive.read(since: nil) else { Issue.record("no book"); return }
        #expect(back == data)
    }

    @Test func ofTwoWritesAtOnceOneIsRefused() async throws {
        let one = try await signedIn(), two = try await signedIn()
        let tag = try await one.write(Data("start".utf8), replacing: nil)
        google.beforeCreate = { self.wait { _ = try? await two.write(Data("two".utf8), replacing: tag) } }
        await #expect(throws: CloudProblem.changed) { try await one.write(Data("one".utf8), replacing: tag) }
        #expect(try await text(one.read(since: tag)) == "two")
    }

    @Test func ofTwoFirstBooksTheEarlierStays() async throws {
        let one = try await signedIn(), two = try await signedIn()
        google.beforeCreate = { self.wait { _ = try? await two.write(Data("two".utf8), replacing: nil) } }
        await #expect(throws: CloudProblem.changed) { try await one.write(Data("one".utf8), replacing: nil) }
        #expect(google.files.count == 1)
        #expect(try await text(one.read(since: nil)) == "two")
    }

    /// Runs the other device to its end from inside the fake server.
    nonisolated private func wait(_ work: @escaping @Sendable () async -> Void) {
        let done = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) { await work(); done.signal() }
        done.wait()
    }

    @Test func removingLeavesNothing() async throws {
        let drive = try await signedIn()
        google.pageSize = 2
        var tag: String?
        for number in 1...4 { tag = try await drive.write(Data("\(number)".utf8), replacing: tag) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("receipt".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        for name in ["a.jpg", "it's.jpg", "c.jpg", "a.jpg"] { try await drive.putPhoto(name, from: file) }
        #expect(google.names() == ["book", "book", "book", "photo.a.jpg", "photo.c.jpg", "photo.it's.jpg"])
        #expect(try await drive.photo("a.jpg") == Data("receipt".utf8))
        #expect(try await drive.photo("none.jpg") == nil)
        try await drive.removePhotos(["a.jpg", "it's.jpg"])
        #expect(google.names() == ["book", "book", "book", "photo.c.jpg"])
        try await drive.removeBook()
        #expect(google.names() == ["photo.c.jpg"])
    }

    // MARK: The whole exchange

    private func device(_ drives: [Cloud: any CloudDrive]) -> (store: Store, sync: CloudSync) {
        let store = Store(fileURL: nil, book: DefaultData.book(base: "TJS")), sync = CloudSync()
        sync.start(store, drives: drives, folder: nil, defaults: nil)
        return (store, sync)
    }

    private func spend(_ amount: Minor, _ store: Store) {
        store.save(Record(type: .expense, amount: amount, accountID: store.book.accounts[0].id, date: .now))
    }

    private func newGoogle() -> GoogleDrive { GoogleDrive(account(), web: web) }

    private func newFolder() -> FolderDrive { FolderDrive(folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)) }

    @Test func twoDevicesMeetOnGoogle() async {
        let phone = device([.google: newGoogle()]), mac = device([.google: newGoogle()])
        spend(1_00, phone.store)
        spend(2_00, mac.store)
        await phone.sync.signIn(.google, browser: agree)
        await mac.sync.signIn(.google, browser: agree)
        await phone.sync.sync()
        #expect(phone.sync.problem == nil && mac.sync.problem == nil)
        #expect(phone.sync.person == CloudPerson(name: "Me", email: "me@gmail.com"))
        #expect(phone.store.book.records.map(\.amount).sorted() == [1_00, 2_00])
        #expect(mac.store.book.records.map(\.amount).sorted() == [1_00, 2_00])
    }

    @Test func aClosedSignInPageChangesNothing() async {
        let phone = device([.google: newGoogle()])
        await phone.sync.signIn(.google) { _, _ in throw CloudProblem.cancelled }
        #expect(!phone.sync.isOn && phone.sync.problem == nil && phone.sync.signingIn == nil)
    }

    @Test func signingInAgainGoesOn() async {
        let phone = device([.google: newGoogle()])
        await phone.sync.signIn(.google, browser: agree)
        google.expireTokens()
        google.refreshWorks = false
        spend(1_00, phone.store)
        await phone.sync.sync()
        #expect(phone.sync.needsSignIn && phone.sync.current == .google)
        google.refreshWorks = true
        await phone.sync.signInAgain(browser: agree)
        #expect(!phone.sync.needsSignIn && phone.sync.problem == nil && phone.sync.lastExchange != nil)
        // Somebody else this time: their Drive is left alone.
        let before = google.files.count
        google.person = "other"
        await phone.sync.signInAgain(browser: agree)
        #expect(!phone.sync.isOn && phone.sync.problem != nil)
        #expect(google.files.count == before)
    }

    @Test func changingTheCloudKeepsBothInOrder() async {
        let folder = newFolder()
        let phone = device([.icloud: folder, .google: newGoogle()]), mac = device([.icloud: folder])
        spend(1_00, phone.store)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        // While signed in to one there is no way into the other.
        await phone.sync.signIn(.google, browser: agree)
        #expect(phone.sync.current == .icloud)
        await phone.sync.signOut()
        await phone.sync.signIn(.google, browser: agree)
        #expect(phone.sync.current == .google)
        phone.store.delete(record: phone.store.book.records[0].id)
        spend(2_00, phone.store)
        await phone.sync.sync()
        spend(3_00, mac.store)
        await mac.sync.sync()
        // Back again: the deletion reaches iCloud, what was added there meanwhile stays.
        await phone.sync.signOut()
        await phone.sync.signIn(.icloud)
        await mac.sync.sync()
        #expect(phone.store.book.records.map(\.amount).sorted() == [2_00, 3_00])
        #expect(mac.store.book.records.map(\.amount).sorted() == [2_00, 3_00])
    }

    @Test func erasingWithOneCloudDoesNotEmptyTheOther() async {
        let phone = device([.icloud: newFolder(), .google: newGoogle()])
        spend(1_00, phone.store)
        await phone.sync.signIn(.icloud)
        await phone.sync.signOut()
        await phone.sync.signIn(.google, browser: agree)
        phone.store.update(tracked: false) { $0 = Book(); $0.deleted = [.everything(.now)] }
        await phone.sync.sync()
        phone.store.setUp(base: "TJS")
        await phone.sync.signOut()
        await phone.sync.signIn(.icloud)
        #expect(phone.store.book.records.map(\.amount) == [1_00])
    }

    /// A new phone: signing in on the first screen brings the book, no setting up.
    @Test func signingInBeforeSettingUpBringsTheBook() async {
        let old = device([.google: newGoogle()])
        spend(1_00, old.store)
        await old.sync.signIn(.google, browser: agree)
        let store = Store(fileURL: nil, book: Book()), sync = CloudSync()
        sync.start(store, drives: [.google: newGoogle()], folder: nil, defaults: nil)
        await sync.signIn(.google, browser: agree)
        #expect(store.book.isSetUp && store.book.records.map(\.amount) == [1_00])
        #expect(sync.problem == nil)
    }

    /// After signing out another person signs in: their own book and account, nothing of the remembered one is used.
    @Test func anotherAccountAfterSigningOutIsAFirstMeeting() async {
        let phone = device([.google: newGoogle()])
        await phone.sync.signIn(.google, browser: agree)
        await phone.sync.signOut()
        google.person = "other"
        await phone.sync.signIn(.google, browser: agree)
        #expect(phone.sync.current == .google && phone.sync.problem == nil)
        #expect(phone.sync.person?.email == "other@gmail.com")
    }

    @Test func signingOutLeavesTheData() async {
        let phone = device([.google: newGoogle()])
        spend(1_00, phone.store)
        await phone.sync.signIn(.google, browser: agree)
        await phone.sync.signOut()
        #expect(!phone.sync.isOn && phone.sync.person == nil)
        #expect(phone.store.book.records.count == 1 && !google.files.isEmpty)
        await phone.sync.signIn(.google, browser: agree)
        #expect(phone.sync.problem == nil && phone.store.book.records.count == 1)
    }
}
