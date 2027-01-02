import Foundation
import Testing
@testable import Hamyon

@MainActor struct AppUpdateTests {
    private let store = UserDefaults(suiteName: "update-\(UUID().uuidString)")!

    private func release(_ version: String, system: String = "26.0") -> AppRelease {
        AppRelease(version: version, minimumSystem: system, page: URL(string: "https://apps.apple.com/app/id1")!, notes: "")
    }

    private func update(_ current: String = "1.10.1") -> AppUpdate {
        AppUpdate(defaults: store, current: AppVersion(current), system: AppVersion("26.4"), allowed: true)
    }

    @Test func versionsAreComparedByNumbers() throws {
        #expect(try #require(AppVersion("1.9.2")) < #require(AppVersion("1.10")))
        #expect(AppVersion("1.10") == AppVersion("1.10.0"))
        #expect(AppVersion("1.x") == nil)
        #expect(AppVersion("") == nil)
    }

    @Test func theAnswerOfTheStoreIsRead() {
        func answer(_ page: String) -> Data {
            Data(#"{"resultCount":1,"results":[{"version":"1.11","minimumOsVersion":"26.0","trackViewUrl":"\#(page)","releaseNotes":" Новое \n"}]}"#.utf8)
        }
        let good = AppRelease.parse(answer("https://apps.apple.com/tj/app/id1"))
        #expect(good?.version == "1.11")
        #expect(good?.notes == "Новое")
        #expect(AppRelease.parse(answer("https://example.com/app")) == nil)
        #expect(AppRelease.parse(answer("http://apps.apple.com/app")) == nil)
        #expect(AppRelease.parse(Data(#"{"resultCount":0,"results":[]}"#.utf8)) == nil)
        #expect(AppRelease.parse(Data("<html>".utf8)) == nil)
    }

    @Test func onlyANewerVersionForThisSystemIsOffered() {
        let current = AppVersion("1.10.1"), system = AppVersion("26.4")
        #expect(release("1.11").isNewer(than: current, on: system))
        #expect(!release("1.10.1").isNewer(than: current, on: system))
        #expect(!release("1.9.2").isNewer(than: current, on: system))
        #expect(!release("1.11", system: "27.0").isNewer(than: current, on: system))
    }

    @Test func theCheckIsOnceADayAndAFailureIsNotCounted() async {
        let update = update(), start = Date(timeIntervalSince1970: 1_800_000_000)
        var asked = 0
        await update.check(now: start) { asked += 1; return nil }
        await update.check(now: start) { asked += 1; return self.release("1.11") }
        await update.check(now: start.addingTimeInterval(3600)) { asked += 1; return self.release("1.12") }
        #expect(asked == 2)
        #expect(update.offered?.version == "1.11")
        await update.check(now: start.addingTimeInterval(25 * 3600)) { asked += 1; return self.release("1.12") }
        #expect(asked == 3)
        #expect(update.offered?.version == "1.12")
    }

    @Test func aClosedCardComesBackForTheNextVersionOnly() async {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let first = update()
        await first.check(now: start) { self.release("1.11") }
        first.hideOffer()
        #expect(first.offered == nil)
        #expect(first.release?.version == "1.11")
        let second = update()
        #expect(second.offered == nil)
        await second.check(now: start.addingTimeInterval(25 * 3600)) { self.release("1.12") }
        #expect(second.offered?.version == "1.12")
        // Installed: nothing is left to offer.
        #expect(update("1.12").release == nil)
    }

    @Test func newsComeOnceAndNotToANewUser() {
        let new = update()
        new.settle(isSetUp: false)
        #expect(new.news.isEmpty)
        let sameUserLater = update()
        sameUserLater.settle(isSetUp: true)
        #expect(sameUserLater.news.isEmpty)

        store.removeObject(forKey: "HamyonLastVersion")
        let old = update()
        old.settle(isSetUp: true)
        #expect(!old.news.isEmpty)
        old.newsShown()
        #expect(old.news.isEmpty)
        let again = update()
        again.settle(isSetUp: true)
        #expect(again.news.isEmpty)
    }

    @Test func newsAreOfTheVersionsMissed() throws {
        let known = try #require(AppVersion("1.10.1"))
        #expect(NewsItem.since(known, upTo: known).isEmpty)
        #expect(NewsItem.since(nil, upTo: try #require(AppVersion("1.9"))).isEmpty)
        for release in NewsItem.releases { #expect(AppVersion(release.version) != nil) }
    }

    @Test func starsOpenOnThePageOfTheApp() async throws {
        let defaults = try #require(UserDefaults(suiteName: "AppUpdateTests-\(UUID().uuidString)"))
        let update = AppUpdate(defaults: defaults, current: AppVersion("1.0"), system: AppVersion("26.0"), allowed: true)
        // Not in the store yet, then there.
        #expect(await update.reviewPage { nil } == nil)
        let page = AppRelease(version: "1.0", minimumSystem: "26.0", page: URL(string: "https://apps.apple.com/tj/app/id1?uo=4")!, notes: "")
        #expect(await update.reviewPage { page }?.absoluteString == "https://apps.apple.com/tj/app/id1?uo=4&action=write-review")
    }
}
