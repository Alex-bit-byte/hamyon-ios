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

    @Test func forgivingStaysInTheCalendarOnItsDay() {
        var book = sample()
        let november = Period(mode: .month, anchor: date(11, 1)).range
        book.debts[0].setState(.forgiven, at: date(11, 15))
        #expect(!book.events(of: book.debts, in: november).contains { $0.kind == .due }, "nothing is due any more")
        #expect(book.events(of: [book.debts[0]], in: november).filter { $0.kind == .settled }.map(\.date) == [date(11, 15)])
        // Without a date, as in older files, the last change stands for it.
        book.debts[0].settledAt = nil
        book.debts[0].modified = date(11, 16)
        #expect(book.events(of: [book.debts[0]], in: november).last { $0.kind == .settled }?.date == date(11, 16))
        book.debts[0].setState(.active)
        #expect(!book.events(of: book.debts, in: november).contains { $0.kind == .settled }, "repaid in full, the other debt ends with its repayment")
    }

    @Test func aLoanShowsItsPaymentsExtrasAndStart() {
        var book = sample()
        var loan = Loan(name: "Авто", lender: "Банк", principal: 1200_00, annualRate: 0, termMonths: 12, start: date(10, 20), firstPayment: date(11, 5),
                        accountID: book.accounts[0].id, handled: 1)
        loan.extras = [LoanExtraPayment(date: date(11, 12), amount: 110_00, afterPayments: 1)]
        book.loans = [loan]
        #expect(book.loans(matching: "банк").count == 1 && book.loans(matching: "дом").isEmpty)
        let loans = [(loan: loan, summary: book.summary(of: loan))]
        let november = book.events(of: loans, in: Period(mode: .month, anchor: date(11, 1)).range)
        #expect(november.map { AppCalendar.current.component(.day, from: $0.date) } == [5, 12])
        #expect(book.spending(on: november) == 210_00)
        let october = book.events(of: loans, in: Period(mode: .month, anchor: date(10, 1)).range)
        #expect(october.count == 1 && book.spending(on: october) == 0, "the money received is not a payment")
        let december = book.events(of: loans, in: Period(mode: .month, anchor: date(12, 1)).range)
        guard case .payment(let row, isNext: true)? = december.first?.kind else { Issue.record("the next payment"); return }
        #expect(!row.isPaid)
    }

    @Test func theNearestDaysStartWithOverdueOnesAndCountWholeDays() {
        var book = sample()
        let account = book.accounts[0].id
        book.debts.append(Debt(direction: .borrowed, person: "Банк", accountID: account, amount: 1_00, date: date(10, 1), dueDate: date(11, 12)))
        book.debts.append(Debt(direction: .lent, person: "Без срока", accountID: account, amount: 1_00, date: date(10, 1)))
        let due = book.dueEvents(of: book.debts)
        #expect(due.map(\.debt.person) == ["Банк", "Фаррух"], "closed debts and debts without a day are left out")
        #expect(due.map { $0.daysLeft(now: date(11, 13)) } == [-1, 7])
        #expect(due[1].daysLeft(now: AppCalendar.current.date(from: DateComponents(year: 2026, month: 11, day: 19, hour: 23))!) == 1)
    }
}
