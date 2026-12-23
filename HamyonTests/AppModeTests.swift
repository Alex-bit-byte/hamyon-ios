import Foundation
import Testing
@testable import Hamyon

@MainActor
@Suite struct AppModeTests {
    @Test func simpleModeShowsOnlySwitchedOnSections() {
        #expect(PlanningSection.allCases.allSatisfy { AppMode.full.shows($0, enabled: []) })
        #expect(!PlanningSection.allCases.contains { AppMode.simple.shows($0, enabled: []) })
        #expect(AppMode.simple.shows(.debts, enabled: ["debts"]))
        #expect(!AppMode.simple.shows(.loans, enabled: ["debts"]))
    }

    @Test func quickActionsOfHiddenSectionsGiveWayToPlainOnes() {
        #expect(QuickAction.simple([.transfer, .income, .debt]) { _ in false } == [.transfer, .income, .expense])
        #expect(QuickAction.simple([.transfer, .income, .debt]) { $0 == .debts } == [.transfer, .income, .debt])
        #expect(QuickAction.simple([.template, .loan, .goal]) { _ in false }.count == QuickAction.slots)
    }

    @Test func categoryChartIsFreeForThisMonthOnly() {
        let free = Entitlements(isPlus: false)
        let month = Period(mode: .month)
        #expect(free.allowsCategoryChart(month))
        #expect(!free.allowsCategoryChart(month.shifted(by: -1)))
        #expect(!free.allowsCategoryChart(Period(mode: .year)))
        #expect(Entitlements(isPlus: true).allowsCategoryChart(month.shifted(by: -1)))
    }
}
