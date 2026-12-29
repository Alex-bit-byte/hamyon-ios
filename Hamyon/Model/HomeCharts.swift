import Foundation

/// The charts of the carousel at the top of Home. Which ones and in what order is kept on the device
/// (`AppSettings.homeCharts`); whether the carousel is there at all is `DashboardWidget.balanceTrend` in the book,
/// so older builds and Android still read the file.
enum HomeChart: String, CaseIterable, Identifiable {
    case balance, forecast, days, pace, months, categories

    /// The categories are left out at first: «Куда ушли деньги» shows them on Home already.
    static let usual: [HomeChart] = [.balance, .forecast, .days, .pace, .months]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balance: tr("Баланс")
        case .forecast: tr("К концу месяца")
        case .days: tr("Траты по дням")
        case .pace: tr("Темп трат")
        case .months: tr("Доходы и расходы")
        case .categories: tr("Траты по категориям")
        }
    }

    var purpose: String {
        switch self {
        case .balance: tr("Как менялся за месяц")
        case .forecast: tr("Сколько останется и сколько можно отложить")
        case .days: tr("Сколько ушло в каждый день")
        case .pace: tr("Этот месяц рядом с прошлым")
        case .months: tr("За последние полгода")
        case .categories: tr("На что ушло больше всего")
        }
    }

    var icon: String {
        switch self {
        case .balance: "chart.line.uptrend.xyaxis"
        case .forecast: "calendar"
        case .days: "chart.bar"
        case .pace: "speedometer"
        case .months: "arrow.up.arrow.down"
        case .categories: "chart.pie"
        }
    }
}

extension HomeChart {
    /// The forecast used to stand under the carousel for everyone. A set chosen before it became a page gets it
    /// once, after the balance; taken off later, it stays off.
    static func addingForecast(to charts: [HomeChart]) -> [HomeChart] {
        guard !charts.contains(.forecast) else { return charts }
        var result = charts
        result.insert(.forecast, at: charts.firstIndex(of: .balance).map { $0 + 1 } ?? 0)
        return result
    }
}

/// Spending day by day, and the same added up from the first of the month.
struct SpendingPace: Equatable {
    /// Every day of this month up to today, and every day of the month before.
    var now: [Minor]
    var before: [Minor]
    /// The last day of the previous month that is compared with today.
    var comparedDay: Date

    var spent: Minor { now.last ?? 0 }
    /// What was spent by the same day of the previous month. Nil when nothing was.
    var spentBefore: Minor? {
        guard !now.isEmpty, !before.isEmpty else { return nil }
        let sum = before[min(now.count, before.count) - 1]
        return sum > 0 ? sum : nil
    }
}

extension Book {
    func spendingPace(now: Date = .now) -> SpendingPace {
        func addedUp(_ points: [FlowPoint]) -> [Minor] {
            var sum = Minor(0)
            return points.map { sum += $0.expense; return sum }
        }
        let month = Period(mode: .month, anchor: now)
        let previous = month.previous
        let today = addedUp(cashFlow(in: month).filter { $0.start <= now })
        let before = cashFlow(in: previous)
        let index = min(today.count, before.count) - 1
        return SpendingPace(now: today, before: addedUp(before), comparedDay: index >= 0 ? before[index].start : previous.range.start)
    }

    /// Income and expenses of the last months, the current one last. Months before the first record are left out,
    /// but at least three stay, so the chart does not turn into one pair of bars.
    func monthlyFlow(count: Int = 6, now: Date = .now) -> [FlowPoint] {
        var period = Period(mode: .month, anchor: now)
        var result: [FlowPoint] = []
        for _ in 0..<count {
            result.insert(FlowPoint(start: period.range.start, income: total(.income, in: period.range),
                                    expense: total(.expense, in: period.range)), at: 0)
            period = period.previous
        }
        while result.count > 3, let first = result.first, first.income == 0, first.expense == 0 { result.removeFirst() }
        return result
    }

    /// Which of the days above the scale carry their sum: the largest first, none closer than four days to another.
    static func labelledDays(_ days: [Minor], above top: Minor) -> [Int] {
        var chosen: [Int] = []
        for index in days.indices.filter({ days[$0] > top }).sorted(by: { days[$0] > days[$1] })
        where chosen.allSatisfy({ abs($0 - index) > 3 }) { chosen.append(index) }
        return chosen
    }

    /// The top of the scale for daily bars: one big payment (the rent) must not press every other day flat.
    static func dailyCeiling(_ days: [Minor]) -> Minor {
        let paid = days.filter { $0 > 0 }.sorted()
        guard let most = paid.last else { return 1 }
        guard paid.count > 2 else { return most }
        let middle = paid[paid.count / 2]
        return min(most, middle * 4)
    }
}
