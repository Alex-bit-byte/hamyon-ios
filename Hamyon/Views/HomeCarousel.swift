import SwiftUI

/// The top of Home: charts that are turned sideways like pages, with dots under them. A tap opens Statistics.
struct HomeCarousel: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    /// The page left open is the one shown next time.
    @AppStorage("HamyonHomeChart") private var saved = HomeChart.balance.rawValue
    @State private var current: HomeChart?

    static let chartHeight: CGFloat = 116

    var body: some View {
        let allowed = AppSettings.shared.homeCharts.filter { Entitlements.shared.allows(chart: $0) }
        // Only the paid one was chosen and the subscription is over: the balance instead of an empty place.
        let charts = allowed.isEmpty ? [.balance] : allowed
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(charts) { chart in
                            Button { router.openStatistics(chart.page) } label: { page(chart) }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 16)
                                .containerRelativeFrame(.horizontal)
                                .id(chart)
                        }
                    }
                    .scrollTargetLayout()
                }
                // By the pages themselves: `.paging` steps by the whole width, camera margins of a turned iPhone included.
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollPosition(id: $current)
                .scrollDisabled(charts.count < 2)
                // A turned screen has pages of another width: the old offset would show a piece of the next one.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _, _ in
                    guard let open = current else { return }
                    Task { @MainActor in proxy.scrollTo(open, anchor: .leading) }
                }
                // The neighbours stay out of the camera margins.
                .clipped()
                // Another order or set: laid out anew at the open page, else the old offset shows a wrong one.
                .id(charts)
            }
            // The pages run to the edges of the screen.
            .padding(.horizontal, -16)
            if charts.count > 1 { dots(charts) }
        }
        .onAppear { if current == nil { current = HomeChart(rawValue: saved).flatMap { charts.contains($0) ? $0 : nil } ?? charts.first } }
        .onChange(of: current) { _, new in if let new { saved = new.rawValue } }
        .onChange(of: charts) { _, new in if let current, !new.contains(current) { self.current = new.first } }
        .sensoryFeedback(.selection, trigger: current) { old, _ in old != nil }
    }

    /// Also buttons: with a mouse there is nothing to swipe with.
    private func dots(_ charts: [HomeChart]) -> some View {
        HStack(spacing: 0) {
            ForEach(charts) { chart in
                let on = chart == (current ?? charts.first)
                Button { withAnimation { current = chart } } label: {
                    Capsule().fill(on ? Palette.accent : Color.primary.opacity(0.18))
                        .frame(width: on ? 18 : 6, height: 6)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(chart.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(.snappy, value: current)
    }

    // MARK: Pages

    @ViewBuilder private func page(_ chart: HomeChart) -> some View {
        let book = store.book
        switch chart {
        case .balance:
            let month = Period(mode: .month)
            let change = store.cached("home.change") { Book.change(current: $0.totalBalance(), previous: $0.totalBalance(at: month.range.start)) }
            frame(chart, note: change.map { "\($0 >= 0 ? "+" : "−")\(abs($0).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "ru_RU")))) % с начала месяца" },
                  tint: (change ?? 0) >= 0 ? Palette.income : Palette.expense) {
                Trajectory(points: store.cached("home.trend") { $0.balanceTrend(in: month) }, range: month.range,
                           forecastEnd: store.cached("home.forecast") { $0.forecast(to: month.range) }?.end)
            }
        case .days:
            let days = store.cached("home.days") { $0.cashFlow(in: Period(mode: .month)) }
            let today = days.last { $0.start <= .now }?.expense ?? 0
            frame(chart, note: "Сегодня \(Money.format(today, book.baseCurrency))") {
                if days.contains(where: { $0.expense > 0 }) { DayBars(days: days) } else { nothing }
            }
        case .pace:
            let pace = store.cached("home.pace") { $0.spendingPace() }
            frame(chart, note: comparison(pace), tint: (pace.spentBefore ?? pace.spent) >= pace.spent ? Palette.income : Palette.expense) {
                if pace.spent > 0 || pace.spentBefore != nil { PaceLines(pace: pace) } else { nothing }
            }
        case .months:
            let months = store.cached("home.months") { $0.monthlyFlow() }
            let saved = (months.last?.income ?? 0) - (months.last?.expense ?? 0)
            frame(chart, note: "В этом месяце \(saved > 0 ? "+" : "")\(Money.format(saved, book.baseCurrency))", tint: saved >= 0 ? Palette.income : Palette.expense) {
                if months.contains(where: { $0.income > 0 || $0.expense > 0 }) { MonthPairs(months: months) } else { nothing }
            }
        case .categories:
            let range = Period(mode: .month).range
            let shares = store.cached("home.shares") { $0.structure(.expense, in: range) }
            frame(chart, note: Money.format(shares.reduce(Minor(0)) { $0 + $1.amount }, book.baseCurrency)) {
                if shares.isEmpty { nothing } else { CategoryRing(shares: shares, currency: book.baseCurrency) }
            }
        }
    }

    /// The same frame for every page, so the screen below does not jump while they are turned.
    private func frame(_ chart: HomeChart, note: String?, tint: Color = Palette.note, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(chart.title).font(.app(size: 16, weight: .bold)).layoutPriority(1)
                Spacer(minLength: 8)
                if let note {
                    Text(note).font(.app(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(tint)
                        .minimumScaleFactor(0.7)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 4)
            content().frame(maxWidth: .infinity).frame(height: Self.chartHeight)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var nothing: some View {
        Text("В этом месяце трат пока нет").font(.app(.subheadline)).foregroundStyle(Palette.note)
    }

    private func comparison(_ pace: SpendingPace) -> String? {
        guard let before = pace.spentBefore else { return nil }
        let gap = pace.spent - before
        let day = pace.comparedDay.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "ru_RU")))
        return gap == 0 ? "Столько же, как к \(day)" : "На \(Money.format(abs(gap), store.book.baseCurrency)) \(gap < 0 ? "меньше" : "больше"), чем к \(day)"
    }
}

extension HomeChart {
    var page: StatisticsPage {
        switch self {
        case .balance: .balance
        case .days, .pace, .categories: .spending
        case .months: .flow
        }
    }
}

/// The dates under a chart of one month.
private struct MonthEdges: View {
    let first: Date
    let last: Date

    var body: some View {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU"))
        HStack {
            Text(first.formatted(style))
            Spacer()
            Text(last.formatted(style))
        }
        .font(.app(size: 11))
        .foregroundStyle(Palette.note)
        .padding(.horizontal, 4)
        .frame(height: 16)
    }
}

/// A bar a day. A day far above the rest is cut at the top and carries its sum.
private struct DayBars: View {
    let days: [FlowPoint]

    var body: some View {
        let top = Book.dailyCeiling(days.map(\.expense))
        let labelled = Book.labelledDays(days.map(\.expense), above: top)
        let today = days.lastIndex { $0.start <= .now } ?? 0
        VStack(spacing: 4) {
            Canvas { context, size in
                let step = size.width / CGFloat(max(1, days.count))
                let width = min(14, step * 0.62)
                let head: CGFloat = 16, full = size.height - head
                let accent = AppTheme.shared.shownColor.trend
                for (index, day) in days.enumerated() {
                    let x = (CGFloat(index) + 0.5) * step
                    let cut = day.expense > top
                    let height = day.expense > 0 ? max(width, full * CGFloat(min(day.expense, top)) / CGFloat(top)) : width
                    let bar = CGRect(x: x - width / 2, y: size.height - height, width: width, height: height)
                    let shape = Path(roundedRect: bar, cornerRadius: width / 2)
                    if day.expense > 0 {
                        let strength = index == today ? 1 : 0.78
                        context.fill(shape, with: .linearGradient(Gradient(colors: [accent.opacity(strength), accent.opacity(strength * 0.9)]),
                                                                  startPoint: CGPoint(x: x, y: bar.minY), endPoint: CGPoint(x: x, y: bar.maxY)))
                    } else {
                        // A day without spending is a dot.
                        context.fill(shape, with: .color(accent.opacity(index > today ? 0.14 : 0.28)))
                    }
                    if cut {
                        // The gap says the bar goes on.
                        context.blendMode = .destinationOut
                        context.fill(Path(CGRect(x: bar.minX - 1, y: bar.minY + 10, width: width + 2, height: 3)), with: .color(.black))
                        context.blendMode = .normal
                        if labelled.contains(index) {
                            let text = context.resolve(Text(Money.compact(day.expense)).font(.app(size: 10, weight: .semibold)).foregroundStyle(Palette.note))
                            let half = text.measure(in: size).width / 2
                            context.draw(text, at: CGPoint(x: min(max(x, half), size.width - half), y: head / 2 - 1))
                        }
                    }
                }
            }
            if let first = days.first, let last = days.last { MonthEdges(first: first.start, last: last.start) }
        }
        .accessibilityHidden(true)
    }
}

/// Spending added up from the first day: this month as a solid line, the previous one dashed.
private struct PaceLines: View {
    let pace: SpendingPace

    var body: some View {
        let accent = AppTheme.shared.shownColor.trend
        let top = CGFloat(max(1, pace.before.last ?? 0, pace.spent))
        let count = CGFloat(max(2, pace.before.count, pace.now.count, AppCalendar.current.range(of: .day, in: .month, for: .now)?.count ?? 31) - 1)
        VStack(spacing: 4) {
            Canvas { context, size in
                func line(_ sums: [Minor]) -> Path {
                    Path { path in
                        for (index, sum) in sums.enumerated() {
                            let point = CGPoint(x: 6 + CGFloat(index) / count * (size.width - 12), y: size.height - 3 - CGFloat(sum) / top * (size.height - 14))
                            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                        }
                    }
                }
                context.stroke(line(pace.before), with: .color(Palette.mute), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [2, 5]))
                let now = line(pace.now)
                if let end = now.currentPoint {
                    var area = now
                    area.addLine(to: CGPoint(x: end.x, y: size.height))
                    area.addLine(to: CGPoint(x: 6, y: size.height))
                    area.closeSubpath()
                    context.fill(area, with: .linearGradient(Gradient(colors: [accent.opacity(0.26), accent.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    context.stroke(now, with: .color(accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    context.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(accent))
                }
            }
            HStack(spacing: 14) {
                legend(.now, accent)
                legend(pace.comparedDay, Palette.mute)
                Spacer()
            }
            .padding(.horizontal, 4)
            .frame(height: 16)
        }
        .accessibilityHidden(true)
    }

    private func legend(_ date: Date, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(color).frame(width: 12, height: 3)
            Text(date.formatted(.dateTime.month(.wide).locale(Locale(identifier: "ru_RU")))).font(.app(size: 11)).foregroundStyle(Palette.note)
        }
    }
}

/// Income and expenses side by side, month by month.
private struct MonthPairs: View {
    let months: [FlowPoint]

    var body: some View {
        let top = CGFloat(max(1, months.map { max($0.income, $0.expense) }.max() ?? 1))
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(months) { month in
                VStack(spacing: 6) {
                    HStack(spacing: 5) {
                        bar(month.income, top, Palette.income)
                        bar(month.expense, top, Palette.expense)
                    }
                    Text(month.start.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "ru_RU"))))
                        .font(.app(size: 11, weight: month.id == months.last?.id ? .bold : .regular))
                        .foregroundStyle(Palette.note)
                        .frame(height: 16)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    /// A round bar in a pale track of its colour. An empty month is the track alone.
    private func bar(_ amount: Minor, _ top: CGFloat, _ color: Color) -> some View {
        let width: CGFloat = 16
        return Capsule().fill(color.opacity(0.13))
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if amount > 0 {
                    // Never lower than a circle, and 22 points of the page are the month's name.
                    Capsule().fill(LinearGradient(colors: [color.mix(with: .white, by: 0.14), color], startPoint: .top, endPoint: .bottom))
                        .frame(height: max(width, (HomeCarousel.chartHeight - 22) * CGFloat(amount) / top))
                }
            }
    }
}

/// A small ring and the three largest categories.
private struct CategoryRing: View {
    let shares: [CategoryShare]
    let currency: String

    var body: some View {
        let rest = shares.dropFirst(3).reduce(Minor(0)) { $0 + $1.amount }
        HStack(spacing: 20) {
            ShareRing(shares: shares, hole: 0.6, corner: 3)
                .frame(width: HomeCarousel.chartHeight, height: HomeCarousel.chartHeight)
            VStack(spacing: 9) {
                ForEach(shares.prefix(3)) { share in
                    line(share.category?.name ?? "Без категории", share.amount, share.category.map { AppColors.color($0.color) } ?? .gray)
                }
                if rest > 0 { line("Остальное", rest, Palette.mute) }
            }
        }
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    private func line(_ name: String, _ amount: Minor, _ color: Color) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name)
            Spacer(minLength: 6)
            Text(Money.format(amount, currency)).fontWeight(.semibold).monospacedDigit()
        }
        .font(.app(size: 13))
        .lineLimit(1)
    }
}
