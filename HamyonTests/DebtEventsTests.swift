import Foundation
import Testing
@testable import Hamyon

struct DebtEventsTests {
    private func date(_ month: Int, _ day: Int) -> Date {
        AppCalendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    private func sample() -> Book {
        var book = Book()
        book.baseCurrency = "TJS"
        book.currencies = [Currency(code: "TJS", rate: 1)]
        let cash = Account(name: "Наличные", currency: "TJS", initialBalance: 0)
        book.accounts = [cash]
        let lent = Debt(direction: .lent, person: "Фаррух", note: "На ремонт", accountID: cash.id, amount: 500_00, date: date(11, 3), dueDate: date(11, 20))
        let closed = Debt(direction: .borrowed, person: "Анна", accountID: cash.id, amount: 100_00, date: date(10, 1), dueDate: date(11, 25), state: .closed)
        book.debts = [lent, closed]
        book.records = [
            Record(type: .expense, amount: 500_00, accountID: cash.id, date: date(11, 3), debtID: lent.id),
            Record(type: .income, amount: 200_00, accountID: cash.id, date: date(11, 10), debtID: lent.id),
            Record(type: .expense, amount: 100_00, accountID: cash.id, date: date(11, 5), debtID: closed.id),
        ]
        return book
    }

    @Test func aMonthShowsGivenReturnedAndDueDays() {
        let book = sample()
        let events = book.events(of: book.debts, in: Period(mode: .month, anchor: date(11, 1)).range)
        #expect(events.map { AppCalendar.current.component(.day, from: $0.date) } == [3, 5, 10, 20])
        // The closed debt is no longer due on the 25th; its opening in October is another month.
        #expect(events.map(\.kind) == [.opened, .repaid(book.records[2]), .repaid(book.records[1]), .due])
        #expect(Set(events.map(\.id)).count == 4)
    }

    @Test func searchLooksAtThePersonAndTheNote() {
        let book = sample()
        #expect(book.debts(matching: " фарр ").map(\.person) == ["Фаррух"])
        #expect(book.debts(matching: "РЕМОНТ").map(\.person) == ["Фаррух"])
        #expect(book.debts(matching: "нет такого").isEmpty)
        #expect(book.debts(matching: "  ").count == 2)
    }
}
