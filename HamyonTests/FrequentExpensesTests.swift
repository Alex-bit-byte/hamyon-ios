import Foundation
import Testing
@testable import Hamyon

@MainActor
struct FrequentExpensesTests {
    private let now = AppCalendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12)) ?? .now
    private let cash = Account(name: "Наличные", kind: .cash, currency: "TJS")
    private let card = Account(name: "Карта", kind: .card, currency: "TJS")

    private func ago(_ days: Int) -> Date { AppCalendar.current.date(byAdding: .day, value: -days, to: now) ?? now }

    private func book() -> (Book, coffee: UUID, market: UUID, taxi: UUID) {
        var book = DefaultData.book(base: "TJS")
        book.accounts = [cash, card]
        let ids = book.categories.filter { $0.kind == .expense }.prefix(3).map(\.id)
        return (book, ids[0], ids[1], ids[2])
    }

    private func spend(_ amount: Minor, _ category: UUID, _ days: Int, from account: UUID? = nil) -> Record {
        Record(type: .expense, amount: amount, accountID: account ?? cash.id, categoryID: category, date: ago(days))
    }

    @Test func theMostUsedComeFirstWithTheirPriceOrAmounts() {
        var (book, coffee, market, taxi) = book()
        book.records = [spend(18_00, coffee, 1, from: card.id), spend(18_00, coffee, 2), spend(18_00, coffee, 3), spend(20_00, coffee, 4),
                        spend(60_00, market, 1), spend(30_00, market, 2), spend(45_00, market, 3),
                        spend(25_00, taxi, 1)]
        let list = book.frequentExpenses(now: now)
        #expect(list.map(\.categoryID) == [coffee, market], "a single taxi is not frequent")
        #expect(list[0].amount == 18_00)
        #expect(list[0].accountID == card.id, "the account used last")
        #expect(list[1].amount == nil)
        #expect(list[1].usual == [30_00, 45_00, 60_00])
    }

    @Test func plansOldOnesAndOtherTypesDoNotCount() {
        var (book, coffee, market, taxi) = book()
        var planned = spend(10_00, coffee, 1); planned.plannedPaymentID = UUID()
        var loan = spend(10_00, coffee, 2); loan.loanID = UUID()
        var income = spend(10_00, taxi, 1); income.type = .income
        book.records = [planned, loan, income, income, spend(5_00, market, 100), spend(5_00, market, 101)]
        #expect(book.frequentExpenses(now: now).isEmpty)
    }

    @Test func ownExpensesGoFirstAndReplaceTheirCategory() {
        var (book, coffee, market, _) = book()
        book.records = [spend(18_00, coffee, 1), spend(18_00, coffee, 2), spend(7_00, market, 1), spend(7_00, market, 2)]
        book.templates = [RecordTemplate(name: "Капучино", amount: 22_00, accountID: UUID(), categoryID: coffee),
                          RecordTemplate(name: "Зарплата", type: .income, amount: 1_00, categoryID: coffee),
                          RecordTemplate(name: "Без категории", amount: 1_00)]
        let list = book.frequentExpenses(now: now)
        #expect(list.map(\.name).first == "Капучино")
        #expect(list.map(\.categoryID) == [coffee, market])
        #expect(list[0].amount == 22_00)
        #expect(list[0].accountID == cash.id, "a deleted account is replaced by the one in use")
        #expect(book.frequentExpenses(limit: 1, now: now).count == 1)
        book.accounts = []
        #expect(book.frequentExpenses(now: now).isEmpty)
    }

    @Test func aTileMakesAnExpenseThatCanBeTakenBack() {
        var (book, coffee, _, _) = book()
        book.records = [spend(18_00, coffee, 1), spend(18_00, coffee, 2)]
        let store = Store(fileURL: nil)
        store.update { $0 = book }
        let entry = FrequentEntry()
        let tile = store.book.frequentExpenses(now: now)[0]
        entry.add(tile, amount: 18_00, to: store)
        entry.add(tile, amount: 18_00, to: store)
        #expect(store.book.records.count == 3, "a double tap records once")
        #expect(store.book.balance(of: cash.id) == -54_00)
        entry.undo(in: store)
        #expect(store.book.records.count == 2)
        #expect(entry.done == nil)
    }

    @Test func theBlockHasAPlaceButIsNotSavedInTheBook() throws {
        #expect(DashboardWidget.home([.lastRecords, .goals], frequentAt: 1) == [.lastRecords, .frequent, .goals])
        #expect(DashboardWidget.home([.lastRecords], frequentAt: 9) == [.lastRecords, .frequent])
        #expect(DashboardWidget.home([.lastRecords], frequentAt: -1) == [.lastRecords])
        let place = AppSettings.shared.frequentPlace
        defer { AppSettings.shared.frequentPlace = place }
        let store = Store(fileURL: nil)
        store.setWidgets([.goals, .frequent, .budgets])
        #expect(store.book.widgets == [.goals, .budgets])
        #expect(AppSettings.shared.frequentPlace == 1)
        store.setWidgets([.goals])
        #expect(AppSettings.shared.frequentPlace == -1)
    }
}
