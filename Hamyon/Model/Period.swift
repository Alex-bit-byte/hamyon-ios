import Foundation

/// The calendar every date calculation uses: weeks start on Monday, Russian month names.
enum AppCalendar {
    static var current: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ru_RU")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }
}

enum PeriodMode: String, CaseIterable, Identifiable, Codable {
    case week, month, year, all, custom

    var id: String { rawValue }

    /// The modes offered in the menu; a custom range is chosen with its own dates.
    static let presets: [PeriodMode] = [.week, .month, .year, .all]

    var title: String {
        switch self {
        case .week: "Неделя"
        case .month: "Месяц"
        case .year: "Год"
        case .all: "Всё время"
        case .custom: "Свой период"
        }
    }
}

/// A half-open range of dates: `start` included, `end` not.
struct DateRange: Hashable {
    var start: Date
    var end: Date

    func contains(_ date: Date) -> Bool { date >= start && date < end }

    var days: Int {
        max(1, AppCalendar.current.dateComponents([.day], from: start, to: end).day ?? 1)
    }

    static let everything = DateRange(start: .distantPast, end: .distantFuture)
}

/// The period shown in records and statistics: a mode and the date it contains.
struct Period: Hashable {
    var mode: PeriodMode
    var anchor: Date
    /// `.custom` only: the chosen days, end day included.
    var customStart: Date?
    var customEnd: Date?

    init(mode: PeriodMode = .month, anchor: Date = .now) {
        self.mode = mode
        self.anchor = anchor
    }

    /// A range of whole days from `start` to `end`, both included.
    static func custom(from start: Date, to end: Date) -> Period {
        var period = Period(mode: .custom, anchor: start)
        period.customStart = min(start, end).startOfDay
        period.customEnd = max(start, end).startOfDay
        return period
    }

    var range: DateRange {
        let calendar = AppCalendar.current
        let component: Calendar.Component
        switch mode {
        case .week: component = .weekOfYear
        case .month: component = .month
        case .year: component = .year
        case .all: return .everything
        case .custom:
            let start = (customStart ?? anchor).startOfDay
            let lastDay = (customEnd ?? anchor).startOfDay
            return DateRange(start: start, end: calendar.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay)
        }
        guard let interval = calendar.dateInterval(of: component, for: anchor) else { return .everything }
        return DateRange(start: interval.start, end: interval.end)
    }

    func shifted(by steps: Int) -> Period {
        let calendar = AppCalendar.current
        let component: Calendar.Component
        switch mode {
        case .week: component = .weekOfYear
        case .month: component = .month
        case .year: component = .year
        case .all: return self
        case .custom:
            // The same number of days, right before or after.
            let range = range
            let days = range.days * steps
            guard let start = calendar.date(byAdding: .day, value: days, to: range.start),
                  let end = calendar.date(byAdding: .day, value: days + range.days - 1, to: range.start) else { return self }
            return .custom(from: start, to: end)
        }
        return Period(mode: mode, anchor: calendar.date(byAdding: component, value: steps, to: anchor) ?? anchor)
    }

    /// The period of the same length right before this one, for the "compared with" percentage.
    var previous: Period { shifted(by: -1) }

    func isCurrent(now: Date = .now) -> Bool { range.contains(now) }

    var title: String {
        let range = range
        switch mode {
        case .week:
            let last = AppCalendar.current.date(byAdding: .day, value: -1, to: range.end) ?? range.end
            let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU"))
            return "\(range.start.formatted(style)) – \(last.formatted(style))"
        case .month:
            let text = anchor.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "ru_RU")))
            return text.prefix(1).uppercased() + text.dropFirst()
        case .year:
            return anchor.formatted(.dateTime.year().locale(Locale(identifier: "ru_RU")))
        case .all:
            return "Всё время"
        case .custom:
            let last = AppCalendar.current.date(byAdding: .day, value: -1, to: range.end) ?? range.end
            let style = Date.FormatStyle.dateTime.day().month(.abbreviated).year(.twoDigits).locale(Locale(identifier: "ru_RU"))
            return "\(range.start.formatted(style)) – \(last.formatted(style))"
        }
    }
}

extension Date {
    /// "Сегодня", "Вчера" or "пн, 3 ноября" (with the year when it is not this year).
    var dayTitle: String {
        let calendar = AppCalendar.current
        if calendar.isDateInToday(self) { return "Сегодня" }
        if calendar.isDateInYesterday(self) { return "Вчера" }
        if calendar.isDateInTomorrow(self) { return "Завтра" }
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.wide).locale(Locale(identifier: "ru_RU"))
        if !calendar.isDate(self, equalTo: .now, toGranularity: .year) { style = style.year() }
        return formatted(style)
    }

    var shortDate: String {
        formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "ru_RU")))
    }

    var startOfDay: Date { AppCalendar.current.startOfDay(for: self) }
    /// The first moment after this day: a record before it belongs to this day or an earlier one.
    var endOfDay: Date { AppCalendar.current.date(byAdding: .day, value: 1, to: startOfDay) ?? self }
}
