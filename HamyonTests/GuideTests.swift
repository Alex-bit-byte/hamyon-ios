import Foundation
import Testing
@testable import Hamyon

struct GuideTests {
    private func defaults() -> UserDefaults {
        let name = "guide-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func guide(_ defaults: UserDefaults, allowed: Bool = true) -> Guide {
        Guide(defaults: defaults, allowed: allowed, forced: false)
    }

    @Test func thoseWhoHadTheAppBeforeSeeNothing() {
        let guide = guide(defaults())
        guide.start(.home)
        #expect(guide.step == nil)
        #expect(guide.pending.isEmpty)
        #expect(guide.tips.isEmpty)
    }

    @Test func aPartGoesInOrderAndEndsOnlyItself() {
        let guide = guide(defaults())
        guide.begin()
        #expect(guide.step == nil)
        guide.start(.home, skipping: [.balance, .hold])
        #expect(guide.step == .cash)
        guide.next()
        #expect(guide.step == .account)
        guide.next()
        #expect(guide.step == .carousel)
        guide.next()
        #expect(guide.step == .pull)
        guide.next()
        #expect(guide.step == .setup)
        guide.next()
        #expect(guide.step == .toRecords)
        guide.next()
        #expect(guide.step == nil)
        #expect(guide.pending == [.records, .statistics, .plans])
        guide.start(.home)
        #expect(guide.step == nil)
    }

    @Test func closedInTheMiddleThePartBeginsAgain() {
        let kept = defaults()
        let first = guide(kept)
        first.begin()
        first.start(.records)
        first.next()
        let later = guide(kept)
        #expect(later.pending.contains(.records))
        later.start(.records)
        #expect(later.step == .calendar)
        #expect(guide(kept, allowed: false).pending.isEmpty)
    }

    @Test func tipsWaitForTheirScreenAndLeaveOnce() {
        let kept = defaults()
        let first = guide(kept)
        first.begin()
        #expect(!first.due(.records))
        first.skipAll()
        #expect(first.due(.records))
        first.dismiss(.records)
        let later = guide(kept)
        #expect(later.pending.isEmpty)
        #expect(later.tips == [.frequent, .planned, .backup])
    }

    @Test func erasingEverythingClearsIt() {
        let kept = defaults()
        let first = guide(kept)
        first.begin()
        first.reset()
        #expect(guide(kept).pending.isEmpty)
        #expect(guide(kept).tips.isEmpty)
    }

    @Test func aScreenBuiltAnewIsNotTakenForGone() {
        let guide = guide(defaults())
        let old = UUID(), new = UUID()
        guide.appeared(.home, token: old)
        guide.appeared(.home, token: new)
        guide.disappeared(.home, token: old)
        #expect(guide.isShown(.home))
        guide.disappeared(.home, token: new)
        #expect(!guide.isShown(.home))
    }

    @Test func leavingTheSectionEndsThePlans() {
        let guide = guide(defaults())
        let token = UUID()
        guide.begin()
        guide.start(.plans)
        #expect(guide.step?.place == .plans)
        for _ in 0..<2 { guide.next() }
        #expect(guide.step?.place == .budgets)
        guide.appeared(.budgets, token: token)
        guide.disappeared(.budgets, token: token)
        #expect(guide.step == nil)
        #expect(!guide.pending.contains(.plans))
    }

    @Test func demoDataAreOfferedOnceTheGuideIsOver() {
        let saved = defaults()
        let guide = guide(saved)
        #expect(!guide.offersDemo)
        guide.begin()
        #expect(!guide.offersDemo)
        guide.start(.home)
        guide.skipAll()
        #expect(guide.offersDemo)
        // Not answered before the app was closed: offered again.
        #expect(self.guide(saved).offersDemo)
        guide.demoOffered()
        #expect(!guide.offersDemo)
        #expect(!self.guide(saved).offersDemo)
        // The guide shown again from the settings does not bring the offer back.
        guide.begin(hurried: true)
        guide.skipAll()
        #expect(!guide.offersDemo)
    }
}
