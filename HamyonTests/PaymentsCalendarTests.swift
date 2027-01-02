import Foundation
import Testing
@testable import Hamyon

struct PaymentsCalendarTests {
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        AppCalendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func month(_ year: Int, _ month: Int) -> DateRange { Period(mode: .month, anchor: date(year, month, 10)).range }

    private func book(_ payment: (UUID) -> PlannedPayment) -> Book {
        var book = Book()
        book.baseCurrency = "TJS"
        book.currencies = [Currency(code: "TJS", rate: 1)]
        let cash = Account(name: "Наличные", currency: "TJS", initialBalance: 0)
        book.accounts = [cash]
        book.planned = [payment(cash.id)]
        return book
    }

    private func day(_ item: PlannedOccurrence) -> Int { AppCalendar.current.component(.day, from: item.date) }

    @Test func showsWhatWasRecordedSkippedAndStillWaits() {
        var book = book { PlannedPayment(name: "Связь", amount: 10_00, accountID: $0, startDate: date(2026, 11, 5), repeatUnit: .week) }
        let id = book.planned[0].id
        // Recorded on the 3rd, before its day: the calendar still keeps it on the 5th.
        book.confirm(id, now: date(2026, 11, 3))
        book.records[0].amount = 12_00
        book.skip(id)
        let items = book.plannedOccurrences(in: month(2026, 11))
        #expect(items.map(day) == [5, 12, 19, 26])
        #expect(items.map(\.state) == [.recorded(book.records[0]), .skipped, .waiting, .waiting])
        #expect(items.map(\.isNext) == [false, false, true, false])
        // The amount really paid, without the skipped one.
        #expect(book.plannedSpending(items) == 32_00)
    }

    @Test func theLastDayOfAShortMonthAndMonthsFarAhead() {
        let book = book { PlannedPayment(name: "Аренда", amount: 1_00, accountID: $0, startDate: date(2026, 1, 31)) }
        #expect(book.plannedOccurrences(in: month(2027, 2)).map(day) == [28])
        #expect(book.plannedOccurrences(in: month(2031, 3)).map(day) == [31])
        #expect(book.plannedOccurrences(in: month(2025, 12)).isEmpty)
    }

    @Test func skippingAheadLosesNoDate() {
        for unit in RepeatUnit.allCases {
            for every in [1, 2, 5] {
                let book = book { PlannedPayment(name: "П", amount: 1_00, accountID: $0, startDate: date(2024, 2, 29), repeatUnit: unit, repeatEvery: every) }
                for (year, number) in [(2024, 2), (2024, 3), (2026, 7), (2029, 2)] {
                    let range = month(year, number)
                    #expect(book.plannedOccurrences(in: range).map(\.date) == book.occurrences(of: book.planned[0], in: range), "\(unit) \(every) \(year)-\(number)")
                }
            }
        }
    }

    @Test func stopsAtTheEndDate() {
        let book = book { PlannedPayment(name: "Курс", amount: 1_00, accountID: $0, startDate: date(2026, 11, 1), repeatUnit: .week, endDate: date(2026, 11, 15)) }
        #expect(book.plannedOccurrences(in: month(2026, 11)).map(day) == [1, 8, 15])
    }

    @Test func theArrowStopsAtTodayOrTheLastRecord() {
        let now = date(2026, 11, 10), month = Period(mode: .month, anchor: now)
        #expect(!month.hasNext(latest: nil, now: now))
        #expect(!month.hasNext(latest: date(2026, 11, 30), now: now))
        #expect(month.hasNext(latest: date(2026, 12, 1), now: now))
        #expect(month.shifted(by: -1).hasNext(latest: nil, now: now))
        #expect(!Period(mode: .all).hasNext(latest: date(2030, 1, 1), now: now))
    }
}
