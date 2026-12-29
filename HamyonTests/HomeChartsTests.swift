import Foundation
import Testing
@testable import Hamyon

@MainActor @Suite struct HomeChartsTests {
    private let calendar = AppCalendar.current

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .now
    }

    private func book(_ spent: [(Date, Minor)]) -> Book {
        var book = Book()
        let account = Account(name: "Наличные", currency: book.baseCurrency)
        book.accounts = [account]
        book.records = spent.map { Record(type: .expense, amount: $0.1, accountID: account.id, date: $0.0) }
        return book
    }

    @Test func paceComparesTheSameDayOfTheMonthBefore() {
        let pace = book([(day(2026, 11, 2), 100_00), (day(2026, 11, 20), 900_00), (day(2026, 12, 3), 150_00)])
            .spendingPace(now: day(2026, 12, 10))
        #expect(pace.now.count == 10)
        #expect(pace.spent == 150_00)
        #expect(pace.spentBefore == 100_00)
        #expect(calendar.component(.day, from: pace.comparedDay) == 10)
    }

    @Test func paceOnTheLastDayAfterAShorterMonth() {
        let pace = book([(day(2026, 2, 28), 70_00), (day(2026, 3, 31), 50_00)]).spendingPace(now: day(2026, 3, 31))
        #expect(pace.spentBefore == 70_00)
        #expect(calendar.component(.day, from: pace.comparedDay) == 28)
    }

    @Test func nothingToCompareWithoutThePreviousMonth() {
        #expect(book([(day(2026, 12, 3), 150_00)]).spendingPace(now: day(2026, 12, 10)).spentBefore == nil)
    }

    @Test func monthsBeforeTheFirstRecordAreLeftOut() {
        let now = day(2026, 12, 10)
        #expect(book([(day(2026, 9, 3), 1_00)]).monthlyFlow(now: now).count == 4)
        #expect(book([(day(2026, 12, 3), 1_00)]).monthlyFlow(now: now).count == 3)
        #expect(book([(day(2025, 1, 3), 1_00), (day(2026, 7, 3), 1_00)]).monthlyFlow(now: now).count == 6)
    }

    @Test func oneLargeDayDoesNotFlattenTheRest() {
        let days: [Minor] = [10, 0, 12, 11, 500, 0, 9]
        let top = Book.dailyCeiling(days)
        #expect(top == 44)
        #expect(Book.labelledDays(days, above: top) == [4])
        #expect(Book.dailyCeiling([0, 0]) == 1)
        #expect(Book.dailyCeiling([5, 500]) == 500)
    }

    @Test func forecastJoinsAnOldSetOnceAfterTheBalance() {
        #expect(HomeChart.addingForecast(to: [.days, .balance, .pace]) == [.days, .balance, .forecast, .pace])
        #expect(HomeChart.addingForecast(to: [.days]) == [.forecast, .days])
        #expect(HomeChart.addingForecast(to: [.forecast, .days]) == [.forecast, .days])
    }

    @Test func theLargestDayIsLabelledFirst() {
        #expect(Book.labelledDays([90, 0, 200, 0, 0, 0, 0, 80], above: 50) == [2, 7])
    }
}
