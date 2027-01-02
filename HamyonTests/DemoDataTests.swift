import Foundation
import Testing
@testable import Hamyon

@MainActor
struct DemoDataTests {
    private func file() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("hamyon.json")
    }

    private func ownStore(_ url: URL? = nil) -> Store {
        let store = Store(fileURL: url)
        store.setUp(base: "TJS")
        store.save(Record(type: .expense, amount: 12_00, accountID: store.book.accounts[0].id, date: .now))
        return store
    }

    @Test func removingTheDemoBringsTheOwnBookBack() {
        let store = ownStore()
        let own = store.book
        store.showDemo()
        #expect(store.showsDemo)
        #expect(store.book.records.count > 50)
        #expect(store.ownBook == own)
        store.save(Record(type: .expense, amount: 5_00, accountID: store.book.accounts[0].id, date: .now))
        #expect(store.ownBook == own)
        store.removeDemo()
        #expect(!store.showsDemo)
        #expect(store.book == own)
    }

    @Test func theDemoNeverReachesTheOwnFileTheCopyOrTheCloud() throws {
        let url = try file()
        let store = ownStore(url)
        let own = store.book
        var told = 0
        store.onChange = { _, _ in told += 1 }
        store.onEdit = { told += 1 }
        store.showDemo()
        store.save(Record(type: .expense, amount: 5_00, accountID: store.book.accounts[0].id, date: .now))
        store.flush()
        #expect(told == 0)
        #expect(try Store.decode(Data(contentsOf: url)).records.map(\.id) == own.records.map(\.id))
        #expect(try Store.decode(store.backupData()).records.map(\.id) == own.records.map(\.id))
    }

    @Test func theDemoSurvivesARestartAndLeavesNoFileBehind() throws {
        let url = try file()
        let store = ownStore(url)
        store.showDemo()
        let demo = store.book.records.count
        store.flush()
        let again = Store(fileURL: url)
        #expect(again.showsDemo)
        #expect(again.book.records.count == demo)
        #expect(again.ownBook.records.count == 1)
        again.removeDemo()
        let last = Store(fileURL: url)
        #expect(!last.showsDemo)
        #expect(last.book.records.count == 1)
    }

    @Test func whatTheCloudBringsGoesToTheOwnBook() {
        let store = ownStore()
        store.showDemo()
        let demo = store.book
        var merged = store.ownBook
        merged.records.append(Record(type: .expense, amount: 7_00, accountID: merged.accounts[0].id, date: .now))
        store.adopt(merged)
        #expect(store.book == demo)
        #expect(store.ownBook.records.count == 2)
        // Wiped on another device: nothing to come back to, the demo goes too.
        var wiped = Book()
        wiped.deleted = [.everything(.now)]
        store.adopt(wiped)
        #expect(!store.showsDemo)
        #expect(!store.book.isSetUp)
    }

    @Test func aRestoredCopyReplacesTheOwnBookNotTheDemo() throws {
        let store = ownStore()
        let copy = try store.backupData()
        store.showDemo()
        try store.restore(from: copy)
        #expect(!store.showsDemo)
        #expect(store.book.records.count == 1)
    }

    @Test(arguments: CurrencyCatalog.all.map(\.code))
    func theDemoIsInTheMainCurrency(_ code: String) {
        let book = DemoData.book(base: code)
        #expect(book.baseCurrency == code)
        #expect(Set(book.accounts.map(\.currency)).count == 2)
        #expect(book.currencies.allSatisfy { $0.rate > 0 })
        #expect(book.records.allSatisfy { $0.amount > 0 && $0.type == .transfer || $0.categoryID != nil })
        #expect(book.totalBalance() > 0)
    }
}
