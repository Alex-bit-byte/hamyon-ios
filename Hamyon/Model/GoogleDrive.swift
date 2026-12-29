import Foundation

/// The hidden folder of this app on the person's own Google Drive.
///
/// Drive has no «write only if unchanged», so the book is never written over. Every version is a new file, and each one
/// names in advance the identifier of the version after it. Two devices that follow the same version create a file with
/// the same identifier: Google takes the first and answers 409 to the second, which then reads, merges and tries again.
nonisolated struct GoogleDrive: CloudDrive {
    private let me: GoogleAccount
    private let web: URLSession

    init?() {
        guard let id = GoogleAccount.clientID else { return nil }
        self.init(GoogleAccount(clientID: id))
    }

    init(_ account: GoogleAccount, web: URLSession = GoogleAccount.plainWeb) {
        me = account
        self.web = web
    }

    func signIn(_ browser: SignInBrowser) async throws { try await me.signIn(browser) }
    func signOut() async { await me.signOut() }
    func person() async -> CloudPerson? { await me.person }
    func account() async throws -> String { try await me.id() }

    // MARK: The book

    private static let bookName = "book"
    /// Older versions left in place: a device that is slow to write still meets the one it was late for.
    private static let kept = 3

    private struct File: Decodable {
        var id: String
        var name: String
        var createdTime: String
        var appProperties: [String: String]?

        /// The number of the version, counted from one.
        var number: Int { appProperties?["n"].flatMap(Int.init) ?? 0 }
        var next: String? { appProperties?["next"] }
        /// The first version of this book. Two devices that start at the same moment make two.
        var root: String { appProperties?["root"] ?? id }
        /// When that first version was made, by Google's clock.
        var born: String { appProperties?["born"] ?? createdTime }
    }

    /// The versions of the book, oldest first. When there are two books, the one that was started earlier is meant.
    private func versions() async throws -> (book: [File], stray: [File]) {
        let files = try await list("name = '\(Self.bookName)'")
        guard let first = files.min(by: { ($0.born, $0.root) < ($1.born, $1.root) }) else { return ([], []) }
        let book = files.filter { $0.root == first.root }.sorted { $0.number < $1.number }
        return (book, files.filter { $0.root != first.root })
    }

    func read(since tag: String?) async throws -> CloudContent {
        guard let last = try await versions().book.last else { return .empty }
        if last.id == tag { return .unchanged }
        // Gone between the two requests: a newer one took its place.
        guard let data = try await content(last.id) else { throw CloudProblem.changed }
        return .book(data, tag: last.id)
    }

    func write(_ data: Data, replacing tag: String?) async throws -> String {
        let last = try await versions().book.last
        guard last?.id == tag else { throw CloudProblem.changed }
        var properties = ["n": String((last?.number ?? 0) + 1), "next": try await newID()]
        if let last {
            properties["root"] = last.root
            properties["born"] = last.born
        }
        let new = try await create(Self.bookName, data, id: last?.next, properties: properties)
        // Look again: another book may have been started a moment earlier, or this write came far too late.
        let now = try await versions()
        guard now.book.last?.id == new else {
            if now.stray.contains(where: { $0.id == new }) { try await delete(new) }
            throw CloudProblem.changed
        }
        // The book is written. What is left over does no harm and is cleared next time.
        for old in now.book.dropLast(Self.kept) { try? await delete(old.id) }
        return new
    }

    func removeBook() async throws {
        // The newest goes last: until then other devices see the book as it is, not an older one.
        // Again, if a device wrote in between.
        for _ in 0..<3 {
            let all = try await versions()
            if all.book.isEmpty { return }
            for file in all.stray + all.book { try await delete(file.id) }
        }
    }

    // MARK: Photos

    private func photoName(_ name: String) -> String { "photo." + name }

    func photo(_ name: String) async throws -> Data? {
        guard let file = try await list("name = '\(Self.quoted(photoName(name)))'").first else { return nil }
        return try await content(file.id)
    }

    func putPhoto(_ name: String, from file: URL) async throws {
        // A photo never changes under its name.
        guard try await list("name = '\(Self.quoted(photoName(name)))'").isEmpty else { return }
        _ = try await create(photoName(name), Data(contentsOf: file), id: nil, properties: nil)
    }

    func removePhotos(_ names: [String]) async throws {
        guard !names.isEmpty else { return }
        let spare = Set(names.map(photoName))
        for file in try await list("name != '\(Self.bookName)'") where spare.contains(file.name) { try await delete(file.id) }
    }

    // MARK: Requests

    private static let files = "https://www.googleapis.com/drive/v3/files"

    private func list(_ query: String) async throws -> [File] {
        struct Page: Decodable { var files: [File]; var nextPageToken: String? }
        var all: [File] = [], next: String?
        repeat {
            var address = URLComponents(string: Self.files)!
            address.queryItems = [
                URLQueryItem(name: "spaces", value: "appDataFolder"),
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "fields", value: "nextPageToken,files(id,name,createdTime,appProperties)"),
                URLQueryItem(name: "pageSize", value: "1000"),
            ] + (next.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            // Left as it is, a plus would arrive as a space.
            address.percentEncodedQuery = address.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            let page = try JSONDecoder().decode(Page.self, from: try await send(URLRequest(url: address.url!)))
            all += page.files
            next = page.nextPageToken
        } while next != nil
        return all
    }

    private func newID() async throws -> String {
        struct Answer: Decodable { var ids: [String] }
        let request = URLRequest(url: URL(string: Self.files + "/generateIds?count=1&space=appDataFolder")!)
        guard let id = try JSONDecoder().decode(Answer.self, from: try await send(request)).ids.first else { throw CloudProblem.busy }
        return id
    }

    /// Nil when the file is not there any more.
    private func content(_ id: String) async throws -> Data? {
        do { return try await send(URLRequest(url: URL(string: Self.files + "/\(id)?alt=media")!)) } catch Missing.file { return nil }
    }

    private func delete(_ id: String) async throws {
        var request = URLRequest(url: URL(string: Self.files + "/\(id)")!)
        request.httpMethod = "DELETE"
        do { _ = try await send(request) } catch Missing.file {}
    }

    private func create(_ name: String, _ data: Data, id: String?, properties: [String: String]?) async throws -> String {
        struct Head: Encodable { var id: String?; var name: String; var parents = ["appDataFolder"]; var appProperties: [String: String]? }
        struct Answer: Decodable { var id: String }
        let edge = "hamyon-" + UUID().uuidString
        var body = Data("--\(edge)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8)
        body += try JSONEncoder().encode(Head(id: id, name: name, appProperties: properties))
        body += Data("\r\n--\(edge)\r\nContent-Type: application/octet-stream\r\n\r\n".utf8)
        body += data
        body += Data("\r\n--\(edge)--".utf8)
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id")!)
        request.httpMethod = "POST"
        request.setValue("multipart/related; boundary=" + edge, forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try JSONDecoder().decode(Answer.self, from: try await send(request)).id
    }

    private enum Missing: Error { case file }

    private func send(_ request: URLRequest) async throws -> Data {
        var request = request, refused: String?
        while true {
            let token = try await me.token(refused: refused)
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            let (data, status) = try await Self.load(request, web)
            switch status {
            case 200..<300: return data
            case 401 where refused == nil: refused = token
            case 404: throw Missing.file
            default: throw Self.problem(status, data)
            }
        }
    }

    static func load(_ request: URLRequest, _ web: URLSession) async throws -> (Data, Int) {
        do {
            let (data, response) = try await web.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch is URLError {
            throw CloudProblem.offline
        }
    }

    static func problem(_ status: Int, _ data: Data) -> CloudProblem {
        struct Answer: Decodable {
            struct Problem: Decodable { struct Item: Decodable { var reason: String? }; var message: String?; var errors: [Item]? }
            var error: Problem
        }
        let error = try? JSONDecoder().decode(Answer.self, from: data).error
        switch (status, error?.errors?.first?.reason ?? "") {
        case (409, _): return .changed
        case (401, _), (403, "insufficientPermissions"): return .noAccount
        case (403, "storageQuotaExceeded"): return .full
        case (429, _), (500..., _), (403, "rateLimitExceeded"), (403, "userRateLimitExceeded"): return .busy
        default: return .other(tr("Google Диск, \(status)") + (error?.message.map { ": \($0)" } ?? ""))
        }
    }

    private static func quoted(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
    }
}
