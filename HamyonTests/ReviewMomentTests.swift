import Foundation
import Testing
@testable import Hamyon

struct ReviewMomentTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func day(_ number: Int) -> Date { AppCalendar.current.date(byAdding: .day, value: number, to: start)! }

    private func settings() throws -> UserDefaults {
        let name = "ReviewMomentTests-\(UUID().uuidString)"
        return try #require(UserDefaults(suiteName: name))
    }

    @Test func asksOnlyAfterDaysAndRecords() throws {
        let moment = ReviewMoment(defaults: try settings(), version: "1.0", allowed: true)
        #expect(!moment.isDue(now: day(0)))
        for _ in 1..<ReviewMoment.records { moment.recorded(now: day(0)) }
        // Enough days, one record short.
        #expect(!moment.isDue(now: day(ReviewMoment.days)))
        moment.recorded(now: day(1))
        // Enough records, a day short.
        #expect(!moment.isDue(now: day(ReviewMoment.days - 1)))
        #expect(moment.isDue(now: day(ReviewMoment.days)))
    }

    @Test func asksAgainOnlyInANewVersionAfterThePause() throws {
        let defaults = try settings()
        let old = ReviewMoment(defaults: defaults, version: "1.0", allowed: true)
        for _ in 0..<ReviewMoment.records { old.recorded(now: day(0)) }
        old.asked(now: day(10))
        let new = ReviewMoment(defaults: defaults, version: "1.1", allowed: true)
        #expect(!old.isDue(now: day(11)))
        #expect(!new.isDue(now: day(9 + ReviewMoment.pause)))
        #expect(new.isDue(now: day(10 + ReviewMoment.pause)))
        #expect(!old.isDue(now: day(10 + ReviewMoment.pause)))
    }

    @Test func neverAsksInTestsAndDemos() throws {
        let moment = ReviewMoment(defaults: try settings(), version: "1.0", allowed: false)
        for _ in 0..<ReviewMoment.records { moment.recorded(now: day(0)) }
        #expect(!moment.isDue(now: day(30)))
    }
}
