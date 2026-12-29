import Foundation
import Testing
@testable import Hamyon

/// Two devices, one cloud kept in memory: the whole exchange without CloudKit.
@MainActor
@Suite(.serialized)
struct CloudSyncTests {
    private actor MemoryCloud: CloudDrive {
        var file: Data?
        var tag: String?
        var photos: [String: Data] = [:]
        var owner = "me"
        var failure: CloudProblem?
        var writes = 0
        /// Runs once right before the next write, as if another device got in first.
        var beforeWrite: (@Sendable () async -> Void)?

        func set(owner: String) { self.owner = owner }
        func set(failure: CloudProblem?) { self.failure = failure }
        func set(file: Data) { self.file = file; tag = UUID().uuidString }
        func set(beforeWrite: @escaping @Sendable () async -> Void) { self.beforeWrite = beforeWrite }

        func account() async throws -> String { if let failure { throw failure }; return owner }
        func read(since known: String?) async throws -> CloudContent {
            guard let file, let tag else { return .empty }
            return tag == known ? .unchanged : .book(file, tag: tag)
        }
        func write(_ data: Data, replacing known: String?) async throws -> String {
            if let action = beforeWrite { beforeWrite = nil; await action() }
            guard tag == known else { throw CloudProblem.changed }
            file = data
            writes += 1
            let new = UUID().uuidString
            tag = new
            return new
        }
        func photo(_ name: String) async throws -> Data? { photos[name] }
        func putPhoto(_ name: String, from file: URL) async throws { photos[name] = try Data(contentsOf: file) }
        func removePhotos(_ names: [String]) async throws { for name in names { photos[name] = nil } }
        func removeBook() async throws { file = nil; tag = nil }
    }

    private struct Device { let store: Store; let sync: CloudSync }

    private func device(_ cloud: MemoryCloud, book: Book? = nil, folder: URL? = nil) -> Device {
        let store = Store(fileURL: nil, book: book ?? DefaultData.book(base: "TJS")), sync = CloudSync()
        sync.start(store, drives: [.icloud: cloud], folder: folder, defaults: nil)
        return Device(store: store, sync: sync)
    }

    private func spend(_ amount: Minor, _ device: Device) {
        device.store.save(Record(type: .expense, amount: amount, accountID: device.store.book.accounts[0].id, date: .now))
    }

    private func amounts(_ device: Device) -> [Minor] { device.store.book.records.map(\.amount).sorted() }

    @Test func twoDevicesSeeEachOther() async {
        let cloud = MemoryCloud()
        let phone = device(cloud), mac = device(cloud)
        spend(1_00, phone)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        #expect(amounts(mac) == [1_00])
        spend(2_00, mac)
        spend(3_00, phone)
        await mac.sync.sync()
        await phone.sync.sync()
        await mac.sync.sync()
        #expect(amounts(phone) == [1_00, 2_00, 3_00])
        #expect(amounts(mac) == [1_00, 2_00, 3_00])
        #expect(phone.sync.problem == nil && mac.sync.problem == nil)
        // Nothing new: nothing is written.
        let writes = await cloud.writes
        await phone.sync.sync()
        await mac.sync.sync()
        #expect(await cloud.writes == writes)
    }

    @Test func aWriteThatCameSecondIsMergedAndRepeated() async {
        let cloud = MemoryCloud()
        let phone = device(cloud), mac = device(cloud)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        spend(1_00, phone)
        spend(2_00, mac)
        let other = mac.sync
        await cloud.set(beforeWrite: { await other.sync() })
        await phone.sync.sync()
        #expect(amounts(phone) == [1_00, 2_00])
        await mac.sync.sync()
        #expect(amounts(mac) == [1_00, 2_00])
    }

    @Test func offlineEditsGoOutLater() async {
        let cloud = MemoryCloud()
        let phone = device(cloud), mac = device(cloud)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        await cloud.set(failure: .offline)
        spend(1_00, phone)
        await phone.sync.sync()
        #expect(phone.sync.problem == CloudProblem.offline.text(.icloud))
        await cloud.set(failure: nil)
        await phone.sync.sync()
        await mac.sync.sync()
        #expect(amounts(mac) == [1_00])
        #expect(phone.sync.problem == nil)
    }

    @Test func anotherPersonsCloudIsNotTouched() async {
        let cloud = MemoryCloud()
        let phone = device(cloud)
        await phone.sync.signIn(.icloud)
        let writes = await cloud.writes
        await cloud.set(owner: "someone else")
        spend(1_00, phone)
        await phone.sync.sync()
        #expect(!phone.sync.isOn)
        #expect(phone.sync.problem != nil)
        #expect(await cloud.writes == writes)
        #expect(amounts(phone) == [1_00])
    }

    @Test func deletingTheCloudCopyLeavesTheDevicesAlone() async {
        let cloud = MemoryCloud()
        let phone = device(cloud), mac = device(cloud)
        spend(1_00, phone)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        await phone.sync.deleteCloudCopy()
        #expect(await cloud.file == nil)
        await mac.sync.sync()
        #expect(!mac.sync.isOn && !phone.sync.isOn)
        #expect(await cloud.file == nil)
        #expect(amounts(mac) == [1_00] && amounts(phone) == [1_00])
    }

    @Test func erasingEverythingReachesTheOtherDevice() async {
        let cloud = MemoryCloud()
        let phone = device(cloud), mac = device(cloud)
        spend(1_00, phone)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        phone.store.update(tracked: false) { $0 = Book(); $0.deleted = [.everything(.now)] }
        await phone.sync.sync()
        await mac.sync.sync()
        #expect(!mac.store.book.isSetUp && mac.store.book.records.isEmpty)
        // Starting anew on one brings both to the same new book.
        phone.store.setUp(base: "USD")
        await phone.sync.sync()
        await mac.sync.sync()
        #expect(mac.store.book.isSetUp && mac.store.book.baseCurrency == "USD")
    }

    @Test func erasingWithSyncOffDoesNotEmptyTheCloudLater() async {
        let cloud = MemoryCloud()
        let phone = device(cloud)
        spend(1_00, phone)
        await phone.sync.signIn(.icloud)
        await phone.sync.signOut()
        phone.store.update(tracked: false) { $0 = Book(); $0.deleted = [.everything(.now)] }
        phone.store.setUp(base: "TJS")
        await phone.sync.signIn(.icloud)
        #expect(amounts(phone) == [1_00])
    }

    @Test func aBookFromANewerVersionIsLeftAlone() async throws {
        let cloud = MemoryCloud()
        let phone = device(cloud)
        spend(1_00, phone)
        var newer = DefaultData.book(base: "TJS")
        newer.version = Book.currentVersion + 1
        await cloud.set(file: try await CloudSync.pack(newer))
        await phone.sync.signIn(.icloud)
        #expect(phone.sync.problem?.contains("новой версией") == true)
        #expect(await cloud.writes == 0)
        #expect(amounts(phone) == [1_00])
    }

    @Test func anOpenFormHoldsTheMerge() async {
        let cloud = MemoryCloud()
        let phone = device(cloud), mac = device(cloud)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        spend(1_00, phone)
        await phone.sync.sync()
        let form = UUID()
        FormGate.shared.opened(form)
        await mac.sync.sync()
        #expect(amounts(mac).isEmpty)
        FormGate.shared.closed(form)
        await mac.sync.sync()
        #expect(amounts(mac) == [1_00])
    }

    @Test func theMemorySurvivesARelaunch() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cloud = MemoryCloud()
        let phone = device(cloud, folder: folder), mac = device(cloud)
        spend(1_00, phone)
        spend(2_00, phone)
        await phone.sync.signIn(.icloud)
        await mac.sync.signIn(.icloud)
        // Offline: one side deletes, the other edits something else; the first one is started again meanwhile.
        phone.store.delete(record: phone.store.book.records[0].id)
        let again = device(cloud, book: try Store.decode(Store.encode(phone.store.book)), folder: folder)
        spend(3_00, mac)
        await mac.sync.sync()
        await again.sync.signIn(.icloud)
        #expect(amounts(again) == [2_00, 3_00])
        await mac.sync.sync()
        #expect(amounts(mac) == [2_00, 3_00])
    }

    @Test func photosTravelWithTheRecords() async throws {
        let old = PhotoStore.directory
        let one = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let two = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for folder in [one, two] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        defer { PhotoStore.directory = old; for folder in [one, two] { try? FileManager.default.removeItem(at: folder) } }
        let cloud = MemoryCloud()
        let phone = device(cloud), mac = device(cloud)
        PhotoStore.directory = one
        try Data("receipt".utf8).write(to: PhotoStore.url(for: "a.jpg"))
        var record = Record(type: .expense, amount: 1_00, accountID: phone.store.book.accounts[0].id, date: .now)
        record.photos = ["a.jpg"]
        phone.store.save(record)
        await phone.sync.signIn(.icloud)
        PhotoStore.directory = two
        await mac.sync.signIn(.icloud)
        #expect(PhotoStore.exists("a.jpg"))
        mac.store.delete(record: record.id)
        await mac.sync.sync()
        #expect(await cloud.photos.isEmpty)
        PhotoStore.directory = one
        await phone.sync.sync()
        #expect(phone.store.book.records.isEmpty)
        #expect(!PhotoStore.exists("a.jpg"))
    }
}
