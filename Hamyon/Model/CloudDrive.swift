import CloudKit
import Foundation

/// Where the book can lie. The person signs in to one: with two, a book would travel from one to the other through every device.
nonisolated enum Cloud: String, CaseIterable, Sendable {
    case icloud, google

    var name: String {
        switch self {
        case .icloud: "iCloud"
        case .google: tr("Google Диск")
        }
    }
    /// «Удалить из …»
    var from: String {
        switch self {
        case .icloud: "iCloud"
        case .google: tr("Google Диска")
        }
    }
    /// «Данные лежат …»
    var inside: String {
        switch self {
        case .icloud: tr("в вашем iCloud")
        case .google: tr("на вашем Google Диске")
        }
    }
}

/// Why an exchange with the cloud did not happen.
nonisolated enum CloudProblem: Error, Equatable {
    /// Another device wrote first: read again, merge, write again.
    case changed
    case offline, busy, noAccount, full
    /// The person closed the sign-in page.
    case cancelled
    /// Signed in, but did not let the app keep its file there.
    case denied
    case other(String)

    func text(_ cloud: Cloud) -> String {
        switch self {
        case .changed: tr("Другое устройство сейчас тоже обновляет данные. Hamyon повторит сам.")
        case .offline: tr("Нет связи с \(cloud == .icloud ? String("iCloud") : String("Google")). Изменения уйдут, когда она появится.")
        case .busy: tr("\(cloud.name) сейчас не отвечает. Hamyon повторит сам.")
        case .noAccount: cloud == .icloud ? tr("Войдите в iCloud в настройках устройства.") : tr("Google просит войти заново.")
        case .full: cloud == .icloud ? tr("В iCloud закончилось место. Освободите его, и обмен продолжится.")
                                     : tr("На Google Диске закончилось место. Освободите его, и обмен продолжится.")
        case .cancelled: tr("Вход не завершён.")
        case .denied: tr("Без доступа к Google Диску хранить данные негде. Войдите ещё раз и разрешите его на странице Google.")
        case .other(let reason): tr("Обмен не удался: \(reason)")
        }
    }
}

nonisolated enum CloudContent: Sendable {
    case empty
    /// The same as the reader already has.
    case unchanged
    case book(Data, tag: String)
}

/// The user's own cloud, where the whole book lies as one file, with the photos beside it.
/// A write goes through only when the file is still the one the writer has read, so no device overwrites another.
nonisolated protocol CloudDrive: Sendable {
    /// Whose cloud it is: the data of one person must not end up with another.
    func account() async throws -> String
    func read(since tag: String?) async throws -> CloudContent
    /// Returns the tag of the new file; throws `.changed` when the file is not the one with `tag` any more.
    func write(_ data: Data, replacing tag: String?) async throws -> String
    func photo(_ name: String) async throws -> Data?
    func putPhoto(_ name: String, from file: URL) async throws
    func removePhotos(_ names: [String]) async throws
    /// Deletes the book from the cloud. The photos go before it, by `removePhotos`.
    func removeBook() async throws

    /// Asks the person to sign in, when the cloud has an account of its own and nobody is signed in yet.
    func signIn(_ browser: SignInBrowser) async throws
    /// Forgets the account on this device.
    func signOut() async
    /// Who is signed in, to show in the settings.
    func person() async -> CloudPerson?
}

/// The person as the cloud knows them.
nonisolated struct CloudPerson: Codable, Equatable, Sendable {
    var name: String?
    var email: String?
}

/// Shows a sign-in page and returns the address it ended on. Takes the page and the scheme of that address.
typealias SignInBrowser = @MainActor @Sendable (URL, String) async throws -> URL

/// The account of the device is used: nothing to sign in to.
nonisolated extension CloudDrive {
    func signIn(_ browser: SignInBrowser) async throws {}
    func signOut() async {}
    func person() async -> CloudPerson? { nil }
}

/// The private CloudKit database of the user.
nonisolated struct ICloudDrive: CloudDrive {
    /// Without the iCloud right CloudKit stops the app at launch, and only a paid developer account gives that right.
    /// So it is on in the release build, whose `Hamyon-Release.entitlements` asks for it, and off in the debug build,
    /// which a free account can sign (docs/release.md).
    #if DEBUG
    static let containerID: String? = nil
    #else
    static let containerID: String? = "iCloud.com.azizov.hamyon"
    #endif

    private let container: CKContainer
    private var database: CKDatabase { container.privateCloudDatabase }
    private let bookID = CKRecord.ID(recordName: "book")

    init?() {
        guard let id = Self.containerID else { return nil }
        container = CKContainer(identifier: id)
    }

    func account() async throws -> String {
        try await Self.translated {
            guard try await container.accountStatus() == .available else { throw CloudProblem.noAccount }
            return try await container.userRecordID().recordName
        }
    }

    func read(since tag: String?) async throws -> CloudContent {
        try await Self.translated {
            // First without the file: most of the time nothing is new.
            guard let head = try await record(bookID, keys: []) else { return .empty }
            if let tag, head.recordChangeTag == tag { return .unchanged }
            guard let full = try await record(bookID, keys: nil) else { return .empty }
            guard let url = (full["file"] as? CKAsset)?.fileURL, let newTag = full.recordChangeTag else { throw CloudProblem.other(tr("файл в iCloud повреждён")) }
            return .book(try Data(contentsOf: url), tag: newTag)
        }
    }

    func write(_ data: Data, replacing tag: String?) async throws -> String {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        return try await Self.translated {
            let target: CKRecord
            if let tag {
                guard let head = try await record(bookID, keys: []), head.recordChangeTag == tag else { throw CloudProblem.changed }
                target = head
            } else {
                target = CKRecord(recordType: "Book", recordID: bookID)
            }
            target["file"] = CKAsset(fileURL: file)
            let result = try await database.modifyRecords(saving: [target], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: false)
            guard let saved = try result.saveResults[bookID]?.get(), let newTag = saved.recordChangeTag else { throw CloudProblem.offline }
            return newTag
        }
    }

    func photo(_ name: String) async throws -> Data? {
        try await Self.translated {
            guard let url = (try await record(photoID(name), keys: nil)?["file"] as? CKAsset)?.fileURL else { return nil }
            return try Data(contentsOf: url)
        }
    }

    func putPhoto(_ name: String, from file: URL) async throws {
        try await Self.translated {
            let target = CKRecord(recordType: "Photo", recordID: photoID(name))
            target["file"] = CKAsset(fileURL: file)
            // A photo never changes under its name, so writing it twice does no harm.
            let result = try await database.modifyRecords(saving: [target], deleting: [], savePolicy: .allKeys, atomically: false)
            _ = try result.saveResults[target.recordID]?.get()
        }
    }

    func removePhotos(_ names: [String]) async throws { try await remove(names.map(photoID)) }
    func removeBook() async throws { try await remove([bookID]) }

    private func photoID(_ name: String) -> CKRecord.ID { CKRecord.ID(recordName: "photo." + name) }

    private func remove(_ ids: [CKRecord.ID]) async throws {
        try await Self.translated {
            // The server takes up to 400 at a time.
            for start in stride(from: 0, to: ids.count, by: 200) {
                let part = Array(ids[start..<min(start + 200, ids.count)])
                let result = try await database.modifyRecords(saving: [], deleting: part, savePolicy: .allKeys, atomically: false)
                for (_, outcome) in result.deleteResults {
                    do { try outcome.get() } catch let error as CKError where error.code == .unknownItem {}
                }
            }
        }
    }

    private func record(_ id: CKRecord.ID, keys: [String]?) async throws -> CKRecord? {
        do {
            return try await database.records(for: [id], desiredKeys: keys)[id]?.get()
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    private static func translated<T>(_ work: () async throws -> T) async throws -> T {
        do { return try await work() } catch let error as CKError {
            switch error.code {
            case .serverRecordChanged: throw CloudProblem.changed
            case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy, .serverResponseLost: throw CloudProblem.offline
            case .notAuthenticated, .accountTemporarilyUnavailable: throw CloudProblem.noAccount
            case .quotaExceeded: throw CloudProblem.full
            default: throw CloudProblem.other(error.localizedDescription)
            }
        }
    }
}

#if DEBUG
/// A folder that stands in for the cloud: the whole exchange can be tried without an Apple account (`-HamyonCloudFolder <path>`).
nonisolated struct FolderDrive: CloudDrive {
    let folder: URL
    /// Shown as the signed-in person.
    let owner: CloudPerson?

    init(folder: URL, owner: CloudPerson? = nil) {
        self.folder = folder
        self.owner = owner
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private var tagFile: URL { folder.appendingPathComponent("tag") }
    private var bookFile: URL { folder.appendingPathComponent("book") }
    private var tag: String? { try? String(contentsOf: tagFile, encoding: .utf8) }

    func account() async throws -> String { "folder" }
    func person() async -> CloudPerson? { owner }

    func read(since known: String?) async throws -> CloudContent {
        guard let tag else { return .empty }
        return tag == known ? .unchanged : .book(try Data(contentsOf: bookFile), tag: tag)
    }

    func write(_ data: Data, replacing known: String?) async throws -> String {
        guard tag == known else { throw CloudProblem.changed }
        let new = UUID().uuidString
        try data.write(to: bookFile, options: .atomic)
        try Data(new.utf8).write(to: tagFile, options: .atomic)
        return new
    }

    func photo(_ name: String) async throws -> Data? { try? Data(contentsOf: folder.appendingPathComponent("photo." + name)) }
    func putPhoto(_ name: String, from file: URL) async throws {
        try Data(contentsOf: file).write(to: folder.appendingPathComponent("photo." + name), options: .atomic)
    }
    func removePhotos(_ names: [String]) async throws {
        for name in names { try? FileManager.default.removeItem(at: folder.appendingPathComponent("photo." + name)) }
    }
    func removeBook() async throws {
        try? FileManager.default.removeItem(at: tagFile)
        try? FileManager.default.removeItem(at: bookFile)
    }
}
#endif
