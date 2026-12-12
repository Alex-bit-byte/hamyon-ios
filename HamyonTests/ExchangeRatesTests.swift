import Foundation
import Testing
@testable import Hamyon

struct ExchangeRatesTests {
    private let data = Data(#"{"date":"2026-12-12","usd":{"tjs":10,"eur":0.8,"vnd":25000,"bad":0,"text":"x"}}"#.utf8)

    @Test func rateOfAnyPairComesFromTheDollarTable() throws {
        let rates = try #require(ExchangeRates.parse(data))
        #expect(rates.date == "2026-12-12")
        #expect(rates.rate("usd", in: "usd") == nil || rates.rate("usd", in: "usd") == 1)
        #expect(rates.rate("EUR", in: "TJS") == Decimal(string: "12.5"))
        #expect(rates.rate("VND", in: "TJS") == Decimal(string: "0.0004"))
        #expect(rates.rate("GBP", in: "TJS") == nil)
        #expect(rates.perUSD["BAD"] == nil)
    }

    @Test func anotherFileIsRefused() {
        #expect(ExchangeRates.parse(Data("<html>".utf8)) == nil)
        #expect(ExchangeRates.parse(Data(#"{"usd":{}}"#.utf8)) == nil)
    }
}
