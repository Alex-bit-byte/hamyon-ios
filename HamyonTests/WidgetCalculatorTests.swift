import Testing
import Foundation
@testable import Hamyon

/// The same cases as the Android calculator test, so both phones count alike.
struct WidgetCalculatorTests {
    private func type(_ text: String) -> String { text.reduce("") { WidgetCalculator.press($0, String($1)) } }
    private func minor(_ text: String) -> Int64? {
        WidgetCalculator.value(text).map { NSDecimalNumber(decimal: $0 * 100).int64Value }
    }

    @Test func multiplicationGoesFirst() { #expect(minor(type("1250+340×2")) == 193000) }

    @Test func moneyIsExactAndRounded() {
        #expect(minor(type("0,1+0,2")) == 30)
        #expect(minor(type("100÷3")) == 3333)
        #expect(minor(type("200÷3")) == 6667)
    }

    @Test func percentOfRunningSum() {
        #expect(minor(type("1000−10%")) == 90000)
        #expect(minor(type("1000+10%")) == 110000)
        #expect(minor(type("200×25%")) == 5000)
        #expect(minor(type("50%")) == 50)
    }

    @Test func unfinishedAndBadInput() {
        #expect(minor(type("12+")) == 1200)
        #expect(minor("") == nil)
        #expect(minor(type("5÷0")) == nil)
        #expect(minor("мусор") == nil)
        #expect(minor("1++2") == nil)
    }

    @Test func keys() {
        #expect(type("+") == "")
        #expect(type("12+×") == "12×")
        #expect(type(",") == "0,")
        #expect(type("1,2,5") == "1,25")
        #expect(type("1,259") == "1,25")
        #expect(type("05") == "5")
        #expect(type("00") == "0")
        #expect(WidgetCalculator.press("1", "00") == "100")
        #expect(WidgetCalculator.press("12+", "⌫") == "12")
        #expect(WidgetCalculator.press("12+3", "C") == "")
    }

    @Test func equalsKeepsResultForNextStep() {
        #expect(WidgetCalculator.press(type("1250+340×2"), "=") == "1930")
        #expect(WidgetCalculator.press(type("4,5−10"), "=") == "−5,5")
        #expect(minor("−5,5+1") == -450)
        #expect(WidgetCalculator.press("5÷0", "=") == "5÷0")
    }

    @Test func tooBigIsRefused() {
        let max = String(repeating: "9", count: 12)
        #expect(type(max + "9") == max)
        #expect(minor("\(max)×\(max)") == nil)
    }

    @Test func grouping() {
        #expect(WidgetCalculator.pretty("1250+340,5×2000") == "1\u{202F}250 + 340,5 × 2\u{202F}000")
    }

    @Test func recordAmount() {
        #expect(WidgetCalculator.amountForRecord(type("1250+340×2")) == "1930")
        #expect(WidgetCalculator.amountForRecord("") == nil)
        #expect(WidgetCalculator.amountForRecord("−5") == nil)
    }
}
