import Testing
@testable import Hamyon

struct QuickActionTests {
    @Test func emptyLineGivesTheRecommendedButtons() {
        #expect(QuickAction.parse("") == [.transfer, .income, .debt])
    }

    @Test func unknownAndRepeatedNamesAreDropped() {
        #expect(QuickAction.parse("goal,nothing,goal") == [.goal, .transfer, .income])
    }

    @Test func savedChoiceRoundTrips() {
        let actions: [QuickAction] = [.loan, .template, .expense]
        #expect(QuickAction.parse(QuickAction.format(actions)) == actions)
    }

    @Test func actionAlreadyOnAnotherButtonTradesPlaces() {
        #expect(QuickAction.assign([.transfer, .income, .debt], at: 0, .debt) == [.debt, .income, .transfer])
        #expect(QuickAction.assign([.transfer, .income, .debt], at: 1, .goal) == [.transfer, .goal, .debt])
    }
}
