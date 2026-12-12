import Foundation

/// Market rates from the open `currency-api` (CC0, no key): one file saying how many units of each currency
/// one dollar buys. The app's rate ("how much of the main currency one unit is") follows from it for any pair.
struct ExchangeRates: Equatable {
    /// The date of the rates, as the source gives it.
    let date: String
    let perUSD: [String: Decimal]

    /// Significant digits kept in a rate, not decimal places: a cheap currency is worth 0.00004 of the main one.
    static let digits = 8

    /// Nil when this is not the file expected.
    static func parse(_ data: Data) -> ExchangeRates? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let table = root["usd"] as? [String: Any] else { return nil }
        var map: [String: Decimal] = [:]
        for (code, value) in table {
            guard let number = value as? NSNumber, number.doubleValue > 0, number.doubleValue.isFinite else { continue }
            map[code.uppercased()] = number.decimalValue
        }
        return map.isEmpty ? nil : ExchangeRates(date: root["date"] as? String ?? "", perUSD: map)
    }

    /// How many units of `base` one unit of `code` is worth; nil when the source lacks one of them.
    func rate(_ code: String, in base: String) -> Decimal? {
        guard let from = perUSD[code.uppercased()], let to = perUSD[base.uppercased()], from > 0, to > 0 else { return nil }
        var value = to / from
        let exponent = Int(log10(NSDecimalNumber(decimal: value).doubleValue).rounded(.down))
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, Self.digits - 1 - exponent, .plain)
        return rounded > 0 ? rounded : nil
    }

    /// Loads the rates, only when the user asks. The address is always the same: nothing about the user or
    /// their money is in the request. Two mirrors in case one is down.
    static func fetch() async -> ExchangeRates? {
        let addresses = ["https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json",
                         "https://latest.currency-api.pages.dev/v1/currencies/usd.json"]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        for address in addresses {
            guard let url = URL(string: address), let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  // The file is about 10 KB; a broken mirror must not fill the memory.
                  data.count < 1_000_000, let rates = parse(data) else { continue }
            return rates
        }
        return nil
    }
}

extension Store {
    /// New rates for the book's currencies; those the source does not know keep theirs.
    func apply(_ rates: ExchangeRates) -> (updated: Int, missing: [String]) {
        let base = book.baseCurrency
        var updated = 0
        var missing: [String] = []
        for code in book.currencies.map(\.code) where code != base {
            if let rate = rates.rate(code, in: base) { setRate(code, rate: rate); updated += 1 } else { missing.append(code) }
        }
        return (updated, missing)
    }
}
