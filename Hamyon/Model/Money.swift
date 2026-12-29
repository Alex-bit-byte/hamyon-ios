import Foundation
import Observation

/// The currencies offered when adding one: code, name and the sign shown next to amounts.
enum CurrencyCatalog {
    struct Entry: Identifiable {
        let code: String
        let name: String
        let symbol: String
        var id: String { code }
    }

    static var all: [Entry] { [
        Entry(code: "TJS", name: tr("Таджикский сомони"), symbol: tr("смн")),
        Entry(code: "USD", name: tr("Доллар США"), symbol: "$"),
        Entry(code: "EUR", name: tr("Евро"), symbol: "€"),
        Entry(code: "RUB", name: tr("Российский рубль"), symbol: "₽"),
        Entry(code: "UZS", name: tr("Узбекский сум"), symbol: tr("сум")),
        Entry(code: "KZT", name: tr("Казахстанский тенге"), symbol: "₸"),
        Entry(code: "KGS", name: tr("Киргизский сом"), symbol: tr("сом")),
        Entry(code: "CNY", name: tr("Китайский юань"), symbol: "¥"),
        Entry(code: "TRY", name: tr("Турецкая лира"), symbol: "₺"),
        Entry(code: "AED", name: tr("Дирхам ОАЭ"), symbol: "AED"),
        Entry(code: "GBP", name: tr("Фунт стерлингов"), symbol: "£"),
        Entry(code: "JPY", name: tr("Японская иена"), symbol: "¥"),
        Entry(code: "CHF", name: tr("Швейцарский франк"), symbol: "CHF"),
        Entry(code: "UAH", name: tr("Украинская гривна"), symbol: "₴"),
        Entry(code: "BYN", name: tr("Белорусский рубль"), symbol: "Br"),
        Entry(code: "AZN", name: tr("Азербайджанский манат"), symbol: "₼"),
        Entry(code: "GEL", name: tr("Грузинский лари"), symbol: "₾"),
        Entry(code: "AMD", name: tr("Армянский драм"), symbol: "֏"),
        Entry(code: "INR", name: tr("Индийская рупия"), symbol: "₹"),
        Entry(code: "KRW", name: tr("Южнокорейская вона"), symbol: "₩"),
    ] }

    /// The signs that are the same in every language: asked for with every amount on the screen.
    private static let signs = Dictionary(uniqueKeysWithValues: all.map { ($0.code, $0.symbol) })

    static func symbol(_ code: String) -> String {
        switch code {
        case "TJS": tr("смн")
        case "UZS": tr("сум")
        case "KGS": tr("сом")
        default: signs[code] ?? code
        }
    }

    static func name(_ code: String) -> String {
        all.first { $0.code == code }?.name ?? code
    }
}

/// "Hide amounts": every amount on screen becomes dots, remembered across launches.
@Observable
final class Privacy {
    static let shared = Privacy()

    var hidden: Bool { didSet { UserDefaults.standard.set(hidden, forKey: "HamyonHideAmounts") } }

    private init() {
        hidden = UserDefaults.standard.bool(forKey: "HamyonHideAmounts")
    }
}

enum Money {
    /// "1500", "1 500", "1500,5", "1500.50" → minor units. Nil for empty, negative, too many decimals or junk.
    static func parse(_ text: String) -> Minor? {
        let cleaned = text.filter { !$0.isWhitespace && $0 != "\u{00A0}" && $0 != "\u{202F}" }
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
              value >= 0, value < 1_000_000_000_000 else { return nil }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) else { return nil }
        if parts.count == 2, parts[1].count > 2 { return nil }
        return minor(value)
    }

    /// What an amount field may hold: digits and one decimal comma (a typed dot becomes a comma),
    /// at most `decimals` digits after it. Letters, spaces and anything else are dropped as they are typed.
    /// Digits before the comma an amount field accepts: up to 999 999 999 999.
    static let maxWholeDigits = 12

    static func sanitize(_ text: String, decimals: Int = 2) -> String {
        var result = ""
        var fraction: Int?
        var whole = 0
        for character in text {
            if character.isASCII, character.isNumber {
                if let count = fraction {
                    guard count < decimals else { continue }
                    fraction = count + 1
                } else {
                    // Sums of amounts must stay far inside Int64.
                    guard whole < maxWholeDigits else { continue }
                    whole += 1
                }
                result.append(character)
            } else if (character == "," || character == "."), fraction == nil, decimals > 0 {
                result += result.isEmpty ? "0," : ","
                fraction = 0
            }
        }
        return String(result.prefix(15))
    }

    /// Text for the amount field, without grouping, so it parses back: 150050 → "1500,5".
    static func editable(_ amount: Minor) -> String {
        guard amount != 0 else { return "" }
        if amount < 0 { return "-" + editable(-amount) }
        let whole = amount / 100
        let cents = amount % 100
        if cents == 0 { return "\(whole)" }
        return cents % 10 == 0 ? "\(whole),\(cents / 10)" : "\(whole),\(String(format: "%02d", cents))"
    }

    static func decimal(_ amount: Minor) -> Decimal {
        Decimal(amount) / 100
    }

    static func double(_ amount: Minor) -> Double {
        Double(amount) / 100
    }

    static func minor(_ value: Decimal) -> Minor {
        var scaled = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    /// "1 500,50 смн". Whole amounts drop the decimals.
    static func format(_ amount: Minor, _ currency: String, sign: Bool = false, masked: Bool? = nil) -> String {
        if masked ?? Privacy.shared.hidden { return "••• \(CurrencyCatalog.symbol(currency))" }
        let value = decimal(amount)
        let cents = AppSettings.shared.showDecimals && amount % 100 != 0
        let number = value.formatted(.number.precision(.fractionLength(cents ? 2 : 0)).locale(Locale(identifier: "ru_RU")))
        let prefix = sign && amount > 0 ? "+" : ""
        return "\(prefix)\(number) \(CurrencyCatalog.symbol(currency))"
    }

    /// Short form for chart axes and tiles: "12,5 тыс.", "1,2 млн".
    static func compact(_ amount: Minor) -> String {
        if Privacy.shared.hidden { return "•••" }
        let value = double(amount)
        return value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(Language.shared.locale))
    }
}
