import Foundation

/// The calculator of the balance widget, as on Android. The whole state is one string of what was typed:
/// "1250+340×2". Money is counted with `Decimal`, the result is rounded to cents.
enum WidgetCalculator {
    static let operators: Set<Character> = ["+", "−", "×", "÷"]
    private static let maxLength = 40
    private static let maxWhole = 12
    private static let limit = Decimal(string: "1000000000000")!
    private static let defaultsKey = "calculator"

    // MARK: Saved text

    private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.groupID) }
    static var typed: String {
        get { defaults?.string(forKey: defaultsKey) ?? "" }
        set { defaults?.set(newValue, forKey: defaultsKey) }
    }

    // MARK: Keys

    /// The text after a key: digits, "00", ",", "+ − × ÷", "%", "C", "⌫", "=". A key that makes no sense changes nothing.
    static func press(_ text: String, _ key: String) -> String {
        let number = String(text.reversed().prefix { $0.isNumber || $0 == "," }.reversed())
        let last = text.last
        var next = text
        switch key {
        case "C": next = ""
        case "⌫": next = String(text.dropLast())
        case "=":
            if let result = value(text) { next = plain(result) }
        case "%":
            if last?.isNumber == true { next = text + key }
        case ",":
            if last == "%" || number.contains(",") { next = text }
            else if number.isEmpty { next = text + "0," }
            else { next = text + "," }
        case _ where key.count == 1 && operators.contains(key.first!):
            if let last {
                if operators.contains(last) || last == "," { next = String(text.dropLast()) + key } else { next = text + key }
            }
        default:
            guard !key.isEmpty, key.allSatisfy(\.isNumber) else { break }
            if last == "%" { next = text }
            else if number.contains(",") {
                let decimals = number.split(separator: ",", omittingEmptySubsequences: false).last?.count ?? 0
                next = text + key.prefix(max(0, 2 - decimals))
            } else if number.isEmpty { next = text + (key == "00" ? "0" : key) }
            else if number == "0" { next = Int(key) == 0 ? text : String(text.dropLast()) + key }
            else { next = text + key.prefix(max(0, maxWhole - number.count)) }
        }
        return next.count > maxLength && next.count > text.count ? text : next
    }

    // MARK: Value

    /// The result in whole units; an unfinished action at the end is left out.
    /// Nil: nothing typed, a division by zero, rubbish or too big a number.
    static func value(_ text: String) -> Decimal? {
        var chars = Array(text)
        while let end = chars.last, operators.contains(end) || end == "," { chars.removeLast() }
        guard !chars.isEmpty else { return nil }
        var i = chars.first == "−" ? 1 : 0
        let negative = i == 1

        func number() -> (Decimal, Bool)? {
            let start = i
            while i < chars.count, chars[i].isNumber || chars[i] == "," { i += 1 }
            guard var value = Decimal(string: String(chars[start..<i]).replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US")) else { return nil }
            var percent = false
            while i < chars.count, chars[i] == "%" {
                if percent { value /= 100 }
                percent = true
                i += 1
            }
            return (value, percent)
        }

        var sum = Decimal(0)
        var sign = negative ? -1 : 1
        var first = true
        while true {
            guard let head = number() else { return nil }
            var term = head.1 ? head.0 / 100 : head.0
            var alone = true
            while i < chars.count, chars[i] == "×" || chars[i] == "÷" {
                let op = chars[i]; i += 1
                guard let (raw, percent) = number() else { return nil }
                let factor = percent ? raw / 100 : raw
                if op == "÷", factor == 0 { return nil }
                term = op == "×" ? term * factor : term / factor
                if abs(term) >= limit { return nil }
                alone = false
            }
            // "1000 − 10 %" is ten percent of the thousand.
            if !first, alone, head.1 { term = sum * term }
            sum = sign > 0 ? sum + term : sum - term
            first = false
            if abs(sum) >= limit { return nil }
            if i == chars.count { break }
            switch chars[i] {
            case "+": sign = 1
            case "−": sign = -1
            default: return nil
            }
            i += 1
        }
        var rounded = Decimal()
        var scaled = sum
        NSDecimalRound(&rounded, &scaled, 2, .plain)
        return rounded
    }

    /// The result as typed text, to go on counting: 1500.5 → "1500,5".
    static func plain(_ amount: Decimal) -> String {
        var scaled = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        let minor = NSDecimalNumber(decimal: rounded).int64Value
        guard minor != 0 else { return "0" }
        let whole = abs(minor) / 100, cents = abs(minor) % 100
        let body = cents == 0 ? "\(whole)" : (cents % 10 == 0 ? "\(whole),\(cents / 10)" : "\(whole),\(String(format: "%02d", cents))")
        return (minor < 0 ? "−" : "") + body
    }

    /// For the screen: thousands apart, actions with air around them.
    static func pretty(_ text: String) -> String {
        var result = ""
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isNumber {
                var end = i
                while end < chars.count, chars[end].isNumber { end += 1 }
                let digits = Array(chars[i..<end])
                if i > 0, chars[i - 1] == "," { result += String(digits) }
                else {
                    var grouped: [String] = []
                    var index = digits.count
                    while index > 0 { grouped.insert(String(digits[max(0, index - 3)..<index]), at: 0); index -= 3 }
                    result += grouped.joined(separator: "\u{202F}")
                }
                i = end
                continue
            }
            if operators.contains(c), i > 0 { result += " \(c) " } else { result.append(c) }
            i += 1
        }
        return result
    }

    /// What the record form gets: a positive result, as "1250,5", or nothing.
    static func amountForRecord(_ text: String) -> String? {
        guard let result = value(text), result > 0 else { return nil }
        return plain(result)
    }
}
