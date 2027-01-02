import Foundation
import Observation

/// Keeps the book the same on all devices of one person through their own cloud, iCloud or Google Drive.
///
/// One exchange: read the cloud, merge what is new there into the book here (`Book.merged`), write the result back.
/// If another device wrote in between, the write is refused and the exchange starts over.
@Observable
final class CloudSync {
    static let shared = CloudSync()

    /// The cloud the person signed in to; nil while nobody is signed in and the data stay on this device.
    private(set) var current: Cloud?
    /// The cloud whose sign-in page is open.
    private(set) var signingIn: Cloud?
    private(set) var isWorking = false
    private(set) var problem: String?
    /// The cloud has let the person go: nothing moves until they sign in again.
    private(set) var needsSignIn = false
    /// Who is signed in. iCloud tells nothing about the person.
    private(set) var person: CloudPerson?
    private(set) var lastExchange: Date?

    /// The clouds there are to offer.
    private(set) var clouds: [Cloud] = []

    var isOn: Bool { current != nil }
    var isAvailable: Bool { !clouds.isEmpty }

    @ObservationIgnored private var store: Store?
    @ObservationIgnored private var drives: [Cloud: any CloudDrive] = [:]
    /// Each cloud is remembered apart: coming back to one goes on from where it was left.
    @ObservationIgnored private var memories: [Cloud: Memory] = [:]
    @ObservationIgnored private var memoryFolder: URL?
    @ObservationIgnored private var defaults: UserDefaults?
    /// The book as it was when it last agreed with that cloud; nil when that has to be found out.
    @ObservationIgnored private var settled: [Cloud: Book] = [:]
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var adopting = false
    /// Photos the cloud did not have, and when it was asked.
    @ObservationIgnored private var absentPhotos: [String: Date] = [:]

    /// What the device remembers of the cloud between launches.
    nonisolated private struct Memory: Codable {
        var account: String?
        var tag: String?
        /// The file with that tag: what both sides had in common, the base of the next merge.
        var file: Data?
        /// Photos known to be in the cloud.
        var photos: Set<String> = []
        var date: Date?
    }

    private static let key = "HamyonCloudSync"
    /// How long to wait after an edit: several in a row go together.
    static let delay: Duration = .seconds(3)

    /// `folder` nil keeps the memory only while the app runs (tests).
    func start(_ store: Store, drives: [Cloud: any CloudDrive], folder: URL?, defaults: UserDefaults? = .standard) {
        self.store = store
        self.drives = drives
        self.defaults = defaults
        clouds = Cloud.allCases.filter { drives[$0] != nil }
        guard isAvailable else { return }
        memoryFolder = folder
        for cloud in clouds {
            guard let file = memoryFile(cloud), let data = try? Data(contentsOf: file) else { continue }
            memories[cloud] = try? JSONDecoder().decode(Memory.self, from: data)
        }
        current = defaults?.string(forKey: Self.key).flatMap(Cloud.init).flatMap { drives[$0] == nil ? nil : $0 }
        lastExchange = current.flatMap { memories[$0]?.date }
        store.onEdit = { [weak self] in self?.bookChanged() }
        FormGate.shared.onAllClosed = { [weak self] in
            guard let self, self.isOn, self.again else { return }
            Task { await self.sync() }
        }
        if let current, let drive = drives[current] {
            Task {
                let found = await drive.person()
                if self.current == current { person = found }
            }
        }
    }

    // MARK: Signing in and out

    /// Signs in to one of the clouds; from then on it is the only one. `browser` shows the sign-in page.
    func signIn(_ cloud: Cloud, browser: SignInBrowser = { _, _ in throw CloudProblem.noAccount }) async {
        guard current == nil, signingIn == nil, let drive = drives[cloud] else { return }
        problem = nil
        signingIn = cloud
        do {
            // A sign-in left from before the app was deleted and installed again would be taken without asking.
            await drive.signOut()
            try await drive.signIn(browser)
            // Another account than last time was chosen on purpose: the books are put together as at a first exchange.
            let account = try await drive.account()
            if let known = memories[cloud]?.account, known != account { forget(cloud) }
            person = await drive.person()
            signingIn = nil
        } catch {
            await drive.signOut()
            signingIn = nil
            if error as? CloudProblem != .cancelled { problem = Self.text(error, cloud) }
            return
        }
        setCurrent(cloud)
        await sync()
    }

    /// The cloud does not take the account any more: the person confirms it once again.
    func signInAgain(browser: SignInBrowser) async {
        guard let cloud = current, signingIn == nil, let drive = drives[cloud] else { return }
        signingIn = cloud
        do {
            await drive.signOut()
            try await drive.signIn(browser)
            if let new = await drive.person() { person = new }
            signingIn = nil
        } catch {
            signingIn = nil
            if error as? CloudProblem != .cancelled { report(error, cloud); needsSignIn = true }
            return
        }
        await sync()
    }

    /// Forgets the account on this device. The data stay both here and in the cloud, and what was in common
    /// is remembered, so signing in again loses nothing.
    func signOut() async {
        guard let cloud = current else { return }
        pending?.cancel()
        pending = nil
        setCurrent(nil)
        await drives[cloud]?.signOut()
    }

    /// Deletes the data from the cloud and signs out. The devices keep theirs.
    func deleteCloudCopy() async {
        guard let cloud = current, let drive = drives[cloud], !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await drive.removePhotos(Array((memories[cloud]?.photos ?? []).union(store?.ownBook.records.flatMap(\.photoNames) ?? [])))
            try await drive.removeBook()
            forget(cloud)
            await signOut()
        } catch {
            report(error, cloud)
        }
    }

    private func setCurrent(_ cloud: Cloud?) {
        problem = nil
        needsSignIn = false
        current = cloud
        if cloud == nil { person = nil }
        lastExchange = cloud.flatMap { memories[$0]?.date }
        defaults?.set(cloud?.rawValue, forKey: Self.key)
    }

    private func stop(_ cloud: Cloud, _ reason: String) async {
        forget(cloud)
        await signOut()
        problem = reason
    }

    private func forget(_ cloud: Cloud) {
        settled[cloud] = nil
        memories[cloud] = nil
        if current == cloud { lastExchange = nil }
        if let file = memoryFile(cloud) { try? FileManager.default.removeItem(at: file) }
    }

    private func memoryFile(_ cloud: Cloud) -> URL? { memoryFolder?.appendingPathComponent(cloud.rawValue + ".json") }

    private func saveMemory(_ cloud: Cloud) {
        guard let file = memoryFile(cloud), let memory = memories[cloud] else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(memory).write(to: file, options: .atomic)
        } catch {
            // An older memory would only make the next merge compare with an older book: nothing is lost by it.
            problem = tr("Не удалось запомнить состояние обмена: \(error.localizedDescription)")
        }
    }

    // MARK: When to exchange

    private func bookChanged() {
        guard !adopting, let store else { return }
        // Erased: that goes to the cloud in use. One that is off is not to be emptied later.
        if store.ownBook.wasErased { for cloud in clouds where cloud != current { forget(cloud) } }
        guard isOn else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            self?.pending = nil
            await self?.sync()
        }
    }

    /// While the app is in front: other devices' changes are looked for every minute.
    func watch() async {
        while !Task.isCancelled {
            await sync()
            try? await Task.sleep(for: .seconds(60))
        }
    }

    /// The app is being left: what waits goes out at once.
    func hurry() async {
        if pending != nil {
            pending?.cancel()
            pending = nil
            await sync()
        }
        await work?.value
    }

    func sync() async {
        guard isOn else { return }
        if isWorking { again = true; return }
        isWorking = true
        // Apart from the caller: leaving the screen stops the caller, and an exchange halfway would have to start over.
        let task = Task {
            while let cloud = current, let drive = drives[cloud], let store, store.blockedReason == nil {
                await sync(store, cloud, drive)
                // Signed in to another cloud meanwhile: now that one. Asked again while the photos went: once more.
                if current == cloud, !again || FormGate.shared.isAnyOpen { break }
            }
            isWorking = false
            work = nil
        }
        work = task
        await task.value
    }

    private func sync(_ store: Store, _ cloud: Cloud, _ drive: any CloudDrive) async {
        do {
            repeat {
                again = false
                guard try await exchange(store, cloud, drive) else { return }
            } while again
            try await exchangePhotos(store, cloud, drive)
            guard current == cloud else { return }
            problem = nil
            needsSignIn = false
            lastExchange = .now
            memories[cloud]?.date = lastExchange
            saveMemory(cloud)
        } catch {
            if current == cloud { report(error, cloud) }
        }
    }

    private func report(_ error: Error, _ cloud: Cloud) {
        problem = Self.text(error, cloud)
        needsSignIn = cloud == .google && error as? CloudProblem == .noAccount
    }

    private static func text(_ error: Error, _ cloud: Cloud) -> String {
        if let known = error as? CloudProblem { return known.text(cloud) }
        if let newer = error as? Store.StoreError { return newer.localizedDescription }
        return CloudProblem.other(error.localizedDescription).text(cloud)
    }

    // MARK: One exchange

    /// False when it had to be put off or sync was turned off.
    private func exchange(_ store: Store, _ cloud: Cloud, _ drive: any CloudDrive) async throws -> Bool {
        let account = try await drive.account()
        guard current == cloud else { return false }
        if let known = memories[cloud]?.account, known != account {
            await stop(cloud, cloud == .icloud ? tr("На устройстве сменился аккаунт iCloud, поэтому вы вышли. Данные остались на этом устройстве.")
                                         : tr("Это другой аккаунт Google, поэтому вы вышли. Данные остались на этом устройстве. Войдите снова, если хотите соединить их с тем аккаунтом."))
            return false
        }
        for _ in 0..<8 {
            guard current == cloud else { return false }
            let content = try await drive.read(since: memories[cloud]?.tag)
            guard current == cloud else { return false }
            switch content {
            case .empty:
                if memories[cloud]?.tag != nil {
                    await stop(cloud, tr("Данных \(cloud.inside) больше нет, их удалили. На этом устройстве всё осталось. Войдите, чтобы загрузить их снова."))
                    return false
                }
            case .unchanged: break
            case .book(let file, let tag):
                guard try await take(file, tag: tag, account: account, store, cloud) else { return false }
            }
            guard current == cloud else { return false }
            if try await agrees(store, cloud) { return true }
            let book = store.ownBook
            // A book that was never set up has nothing to send.
            guard book.isSetUp || book.wasErased else { return true }
            let file = try await Self.pack(book)
            try keep(store)
            do {
                let tag = try await drive.write(file, replacing: memories[cloud]?.tag)
                remember(file, tag: tag, account: account, cloud)
                settled[cloud] = book
                return true
            } catch CloudProblem.changed {
                continue
            }
        }
        throw CloudProblem.changed
    }

    /// Merges the cloud's book into the one here. False when a form is open: it holds a copy of what it edits,
    /// and saving it over a book that changed underneath would undo the other device's work.
    private func take(_ file: Data, tag: String, account: String, _ store: Store, _ cloud: Cloud) async throws -> Bool {
        var remote = try await Self.unpack(file)
        remote.migrate()
        var base = try await memories[cloud]?.file.asyncMap(Self.unpack)
        base?.migrate()
        while true {
            let before = store.ownBook
            // As it will be read from the file: with times in whole seconds, like the other two.
            let local = try await Self.unpack(Self.pack(before))
            guard current == cloud else { return false }
            guard !FormGate.shared.isAnyOpen else { again = true; return false }
            guard store.ownBook == before else { continue }
            let merged = Book.merged(base: base, local: local, remote: remote)
            if merged != local {
                // Copies are few, so one is made only when much is about to change.
                if base == nil || !merged.isSetUp || merged.records.count < local.records.count - 20 { store.makeSnapshot(daily: false) }
                adopting = true
                store.adopt(merged)
                adopting = false
            }
            // The book first: a device that remembers more than it has would take the difference for its own edits.
            try keep(store)
            // The files of the records another device deleted: nothing else would ever remove them here.
            PhotoStore.delete(Array(Set(before.records.flatMap(\.photoNames)).subtracting(merged.records.flatMap(\.photoNames))))
            remember(file, tag: tag, account: account, cloud)
            settled[cloud] = merged == remote ? store.ownBook : nil
            return true
        }
    }

    /// The book must be in its file before the exchange is remembered: after a restart an older file would look
    /// like edits made here, and they would undo what the other devices did.
    private func keep(_ store: Store) throws {
        guard store.flush() else { throw CloudProblem.other(tr("на устройстве не удалось сохранить данные, проверьте свободное место.")) }
    }

    /// Whether the book here is what the cloud has.
    private func agrees(_ store: Store, _ cloud: Cloud) async throws -> Bool {
        let book = store.ownBook
        if let known = settled[cloud] { return known == book }
        guard let file = memories[cloud]?.file else { return false }
        var common = try await Self.unpack(file)
        common.migrate()
        guard try await Self.unpack(Self.pack(book)) == common else { return false }
        settled[cloud] = book
        return true
    }

    private func remember(_ file: Data, tag: String, account: String, _ cloud: Cloud) {
        memories[cloud, default: Memory()].file = file
        memories[cloud]?.tag = tag
        memories[cloud]?.account = account
        saveMemory(cloud)
    }

    // MARK: Photos

    private func exchangePhotos(_ store: Store, _ cloud: Cloud, _ drive: any CloudDrive) async throws {
        let used = Set(store.ownBook.records.flatMap(\.photoNames))
        defer { saveMemory(cloud) }
        for name in used.sorted() {
            guard current == cloud else { return }
            if PhotoStore.exists(name) {
                guard memories[cloud]?.photos.contains(name) != true else { continue }
                try await drive.putPhoto(name, from: PhotoStore.url(for: name))
                memories[cloud]?.photos.insert(name)
            } else {
                if let asked = absentPhotos[name], Date.now.timeIntervalSince(asked) < 600 { continue }
                guard let data = try await drive.photo(name) else { absentPhotos[name] = .now; continue }
                try PhotoStore.write(data, as: name)
                memories[cloud]?.photos.insert(name)
            }
        }
        guard current == cloud, let known = memories[cloud]?.photos else { return }
        let spare = known.subtracting(used)
        if !spare.isEmpty {
            try await drive.removePhotos(Array(spare))
            memories[cloud]?.photos.subtract(spare)
        }
    }

    // MARK: The file

    @concurrent nonisolated static func pack(_ book: Book) async throws -> Data {
        try (Store.encode(book) as NSData).compressed(using: .zlib) as Data
    }

    @concurrent nonisolated static func unpack(_ file: Data) async throws -> Book {
        try Store.read((file as NSData).decompressed(using: .zlib) as Data)
    }
}

private extension Optional {
    func asyncMap<T>(_ change: (Wrapped) async throws -> T) async rethrows -> T? {
        guard let self else { return nil }
        return try await change(self)
    }
}

/// Knows whether a form is open. Forms edit a copy, so the book must not be replaced under them.
final class FormGate {
    static let shared = FormGate()
    private var open: Set<UUID> = []
    var onAllClosed: (() -> Void)?
    var isAnyOpen: Bool { !open.isEmpty }

    func opened(_ id: UUID) { open.insert(id) }
    func closed(_ id: UUID) {
        guard open.remove(id) != nil, open.isEmpty else { return }
        onAllClosed?()
    }
}
