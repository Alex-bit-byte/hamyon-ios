import SwiftUI

/// The top of the home screen, as on Android 1.7: the total on a coloured panel, the month's line with where
/// it is heading, and the two numbers that matter.

/// The whole part large; cents and the currency smaller.
struct SplitAmount: View {
    let amount: Minor
    let currency: String
    var size: CGFloat = 52
    var color: Color = AppTheme.shared.shownColor.heroInk
    var minor: Color = AppTheme.shared.shownColor.heroInk.opacity(0.75)

    var body: some View {
        let text = Money.format(amount, currency)
        // Everything from the comma (or after the last digit) is written smaller.
        let cut = text.lastIndex(of: ",") ?? text.lastIndex(where: \.isNumber).map(text.index(after:)) ?? text.endIndex
        let big = text[..<cut].count > 11 ? size * 0.8 : size
        (Text(String(text[..<cut])).font(.app(size: big, weight: .bold)).foregroundStyle(color)
            + Text(String(text[cut...])).font(.app(size: size * 0.52, weight: .bold)).foregroundStyle(minor))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// The gradient behind the date and the total: across, so the bar above and the panel meet without a seam.
struct HeroBackdrop: View {
    var body: some View {
        let colors = AppTheme.shared.shownColor.hero
        LinearGradient(stops: [.init(color: colors[0], location: 0), .init(color: colors[1], location: 0.55),
                               .init(color: colors[2], location: 1)], startPoint: .leading, endPoint: .trailing)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 30, bottomTrailingRadius: 30, style: .continuous))
            // The white panel is almost the colour of the screen: a soft shadow gives it an edge.
            .shadow(color: .black.opacity(AppTheme.shared.shownColor == .white ? 0.1 : 0), radius: 10, y: 3)
    }
}

/// The change since the month began and the month's line with the forecast dashed to its end.
struct MonthTrend: View {
    @Environment(Store.self) private var store
    let book: Book
    let onOpen: () -> Void

    var body: some View {
        let month = Period(mode: .month)
        let points = store.cached("home.trend") { $0.balanceTrend(in: month) }
        let change = store.cached("home.change") { Book.change(current: $0.totalBalance(), previous: $0.totalBalance(at: month.range.start)) }
        let forecastEnd = store.cached("home.forecast") { $0.forecast(to: month.range) }?.end
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                if let change {
                    let up = change >= 0
                    Label("\(abs(change).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "ru_RU")))) % с начала месяца",
                          systemImage: up ? "arrow.up" : "arrow.down")
                        .font(.app(size: 13, weight: .bold))
                        .foregroundStyle(up ? Palette.income : Palette.expense)
                        .padding(.leading, 4)
                }
                Trajectory(points: points, range: month.range, forecastEnd: forecastEnd)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Динамика баланса")
    }
}

/// The balance so far as a line with a soft fill, a dot for today and a dashed way to the month's end.
struct Trajectory: View {
    let points: [BalancePoint]
    let range: DateRange
    let forecastEnd: Minor?

    private func part(_ date: Date) -> CGFloat {
        let length = max(1, range.end.timeIntervalSince(range.start))
        return CGFloat(min(1, max(0, date.timeIntervalSince(range.start) / length)))
    }

    var body: some View {
        if points.count >= 2 {
            let values = points.map(\.balance) + (forecastEnd.map { [$0] } ?? [])
            let low = values.min() ?? 0
            let span = CGFloat(max(1, (values.max() ?? 0) - low))
            let today = part(points[points.count - 1].date)
            VStack(spacing: 4) {
                Canvas { context, size in
                    let top: CGFloat = 12, bottom = size.height - 12
                    func point(_ p: BalancePoint) -> CGPoint {
                        CGPoint(x: part(p.date) * size.width, y: bottom - CGFloat(p.balance - low) / span * (bottom - top))
                    }
                    var line = Path()
                    var previous = point(points[0])
                    line.move(to: previous)
                    for next in points.dropFirst().map(point) {
                        let middle = (previous.x + next.x) / 2
                        line.addCurve(to: next, control1: CGPoint(x: middle, y: previous.y), control2: CGPoint(x: middle, y: next.y))
                        previous = next
                    }
                    var area = line
                    area.addLine(to: CGPoint(x: previous.x, y: size.height))
                    area.addLine(to: CGPoint(x: point(points[0]).x, y: size.height))
                    area.closeSubpath()
                    let accent = AppTheme.shared.shownColor.trend
                    context.fill(area, with: .linearGradient(Gradient(colors: [accent.opacity(0.28), accent.opacity(0)]),
                                                             startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    context.stroke(line, with: .color(accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    if let forecastEnd {
                        let end = CGPoint(x: size.width, y: bottom - CGFloat(forecastEnd - low) / span * (bottom - top))
                        let middle = (previous.x + end.x) / 2
                        var future = Path()
                        future.move(to: previous)
                        future.addCurve(to: end, control1: CGPoint(x: middle, y: previous.y), control2: CGPoint(x: middle, y: end.y))
                        context.stroke(future, with: .color(accent.opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 6]))
                    }
                    let dot = CGPoint(x: min(max(previous.x, 9), size.width - 9), y: previous.y)
                    context.fill(Path(ellipseIn: CGRect(x: dot.x - 9, y: dot.y - 9, width: 18, height: 18)), with: .color(accent.opacity(0.18)))
                    context.fill(Path(ellipseIn: CGRect(x: dot.x - 4, y: dot.y - 4, width: 8, height: 8)), with: .color(accent))
                }
                .frame(height: 96)
                GeometryReader { area in
                    let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU"))
                    let x = today * area.size.width
                    ZStack {
                        HStack {
                            Text(range.start.formatted(style))
                            Spacer()
                            Text((AppCalendar.current.date(byAdding: .day, value: -1, to: range.end) ?? range.end).formatted(style))
                        }
                        .foregroundStyle(Palette.note)
                        // "сегодня" only when it does not run into the dates at the sides.
                        if x > 70, x < area.size.width - 70 {
                            Text("сегодня").foregroundStyle(AppTheme.shared.shownColor.trend).position(x: x, y: 8)
                        }
                    }
                    .font(.app(size: 11))
                }
                .frame(height: 16)
                .padding(.horizontal, 20)
            }
            .accessibilityHidden(true)
        }
    }
}

/// "К концу месяца" and "Можно отложить" under the line. Nothing without a forecast.
struct ForecastStrip: View {
    @Environment(Store.self) private var store
    let book: Book

    var body: some View {
        if let forecast = store.cached("home.forecast", { $0.forecast(to: Period(mode: .month).range) }) {
            VStack(spacing: 0) {
                Rectangle().fill(Color.cardStroke).frame(height: 1)
                HStack(spacing: 0) {
                    cell("К концу месяца", forecast.end, tint: forecast.end < 0 ? Palette.expense : .primary)
                    if forecast.daysLeft > 0, forecast.savings > 0 {
                        Rectangle().fill(Color.cardStroke).frame(width: 1)
                        cell("Можно отложить", forecast.savings, tint: Palette.accent).padding(.leading, 18)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(Color.cardStroke).frame(height: 1)
            }
        }
    }

    /// Without cents: it is an estimate.
    private func cell(_ title: String, _ amount: Minor, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.app(size: 13, weight: .semibold)).foregroundStyle(Palette.note)
            Text("≈ " + Money.format(amount / 100 * 100, book.baseCurrency))
                .font(.app(size: 20, weight: .heavy)).monospacedDigit().foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
