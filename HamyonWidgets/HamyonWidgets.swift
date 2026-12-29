import SwiftUI
import WidgetKit
import Charts
import AppIntents

// Home-screen widgets, as on Android: balance, balance with a chart, quick entry, today, forecast,
// payments, budgets and a "+" button. A tap opens the matching screen of the app through hamyon:// links.

@main struct HamyonWidgetBundle: WidgetBundle {
    var body: some Widget {
        BalanceWidget()
        TrendWidget()
        QuickWidget()
        TodayWidget()
        ForecastWidget()
        PaymentsWidget()
        BudgetsWidget()
        AddWidget()
    }
}

// MARK: Data

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    /// Also takes the language of the app.
    private func load() -> WidgetSnapshot {
        let snapshot = WidgetSnapshot.load()
        if let language = snapshot.language.flatMap(AppLanguage.init(rawValue:)) { Language.shared.use(language) }
        return snapshot
    }

    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: .now, snapshot: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        let loaded = load()
        completion(SnapshotEntry(date: .now, snapshot: context.isPreview || !loaded.isSetUp ? .sample : loaded.on(.now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date.now, loaded = load()
        // The app reloads the widgets when it is left; at midnight they turn the page themselves.
        let calendar = Calendar(identifier: .gregorian)
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)
        let entries = [now, midnight].map { SnapshotEntry(date: $0, snapshot: loaded.on($0)) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

// MARK: Look

private let accent = Color(red: 0.06, green: 0.58, blue: 0.53)
private let expense = Color(red: 0.86, green: 0.35, blue: 0.27)
private let income = Color(red: 0.14, green: 0.60, blue: 0.42)
private let palette: [Color] = [
    Color(red: 0.24, green: 0.60, blue: 0.42), Color(red: 0.80, green: 0.48, blue: 0.21), Color(red: 0.23, green: 0.49, blue: 0.85),
    Color(red: 0.54, green: 0.40, blue: 0.79), Color(red: 0.77, green: 0.54, blue: 0.12), Color(red: 0.85, green: 0.38, blue: 0.31),
    Color(red: 0.18, green: 0.64, blue: 0.63), Color(red: 0.81, green: 0.36, blue: 0.53),
]

private func link(_ path: String) -> URL { URL(string: "hamyon://\(path)")! }

private struct Backdrop: View {
    var body: some View {
        #if os(iOS)
        Color(.secondarySystemBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }
}

private struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1) }
}

private struct Big: View {
    let text: String
    var color: Color = .primary
    var size: CGFloat = 26
    var body: some View {
        Text(text).font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

private struct RoundButton: View {
    let symbol: String
    let title: String
    let tint: Color
    let url: String

    var body: some View {
        Link(destination: link(url)) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(tint.opacity(0.15), in: Capsule())
        }
    }
}

private struct NotSetUp: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "wallet.bifold").font(.system(size: 26)).foregroundStyle(accent)
            Text("Откройте Hamyon").font(.system(size: 13, weight: .semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The shell of every widget: the background and the tap that opens the app, unless the widget has its own buttons.
private struct Frame<Content: View>: View {
    let entry: SnapshotEntry
    var url: String?
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if entry.snapshot.isSetUp { content } else { NotSetUp() }
        }
        .environment(\.locale, Language.shared.locale)
        .containerBackground(for: .widget) { Backdrop() }
        .widgetURL(url.map(link))
    }
}

// MARK: Balance

struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "balance", provider: SnapshotProvider()) { entry in
            BalanceView(entry: entry)
        }
        .configurationDisplayName("Баланс и калькулятор")
        .description("Сколько денег сейчас; большой виджет ещё считает и открывает запись с суммой.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct BalanceView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        if family == .systemLarge {
            CalculatorView(entry: entry)
        } else {
            Frame(entry: entry) {
                VStack(alignment: .leading, spacing: 6) {
                    Caption(tr("Баланс"))
                    Big(text: entry.snapshot.balance, size: 28)
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        RoundButton(symbol: "minus", title: tr("Расход"), tint: expense, url: "record?type=expense")
                        RoundButton(symbol: "plus", title: tr("Доход"), tint: income, url: "record?type=income")
                    }
                }
            }
        }
    }
}

/// A key press: the text is kept in the shared folder, so the widget redraws without opening the app.
struct CalculatorKey: AppIntent {
    static let title: LocalizedStringResource = "Клавиша калькулятора"
    static let isDiscoverable = false

    @Parameter(title: "Клавиша") var key: String

    init() {}
    init(_ key: String) { self.key = key }

    @MainActor func perform() async throws -> some IntentResult {
        WidgetCalculator.typed = WidgetCalculator.press(WidgetCalculator.typed, key)
        return .result()
    }
}

private struct CalculatorView: View {
    let entry: SnapshotEntry
    private let rows = [["C", "⌫", "%", "÷"], ["7", "8", "9", "×"], ["4", "5", "6", "−"], ["1", "2", "3", "+"], ["00", "0", ",", "="]]

    var body: some View {
        let typed = WidgetCalculator.typed
        let value = WidgetCalculator.value(typed)
        let result = value.map { WidgetCalculator.pretty(WidgetCalculator.plain($0)) } ?? (typed.isEmpty ? "0" : tr("Ошибка"))
        let amount = WidgetCalculator.amountForRecord(typed).flatMap { $0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) }
        Frame(entry: entry) {
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Caption(tr("Баланс"))
                        Big(text: entry.snapshot.balance, size: 22)
                    }
                    Spacer(minLength: 6)
                    RoundButton(symbol: "minus", title: tr("Расход"), tint: expense, url: "record?type=expense" + (amount.map { "&amount=\($0)" } ?? ""))
                        .frame(width: 92)
                    RoundButton(symbol: "plus", title: tr("Доход"), tint: income, url: "record?type=income" + (amount.map { "&amount=\($0)" } ?? ""))
                        .frame(width: 92)
                }
                VStack(alignment: .trailing, spacing: 0) {
                    Text(WidgetCalculator.pretty(typed)).font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(height: 16)
                    Text(result).font(.system(size: 30, weight: .bold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.4)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                VStack(spacing: 5) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 5) {
                            ForEach(row, id: \.self) { key in
                                Button(intent: CalculatorKey(key)) { Keycap(key: key) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

private struct Keycap: View {
    let key: String
    private var isOperator: Bool { WidgetCalculator.operators.contains(key.first ?? " ") && key.count == 1 }

    var body: some View {
        Text(key)
            .font(.system(size: 20, weight: key == "=" ? .bold : .medium, design: .rounded))
            .foregroundStyle(key == "=" ? Color.white : isOperator ? accent : ["C", "⌫", "%"].contains(key) ? Color.secondary : Color.primary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(key == "=" ? accent : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: Balance and chart

struct TrendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "trend", provider: SnapshotProvider()) { entry in
            Frame(entry: entry, url: "screen/statistics") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Caption(tr("Баланс"))
                            Big(text: entry.snapshot.balance, size: 26)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Caption(entry.snapshot.forecastNote)
                            Text(entry.snapshot.forecast).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        }
                    }
                    if entry.snapshot.trend.count > 1 {
                        let values = entry.snapshot.trend
                        Chart {
                            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                                AreaMark(x: .value("День", index), y: .value("Баланс", value))
                                    .foregroundStyle(LinearGradient(colors: [accent.opacity(0.35), accent.opacity(0)], startPoint: .top, endPoint: .bottom))
                                LineMark(x: .value("День", index), y: .value("Баланс", value))
                                    .foregroundStyle(accent)
                                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            }
                        }
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                        .chartYScale(domain: (values.min() ?? 0)...max((values.max() ?? 1), (values.min() ?? 0) + 1))
                    } else {
                        Spacer()
                    }
                }
            }
        }
        .configurationDisplayName("Баланс и график")
        .description("Баланс за две недели и куда он идёт к концу месяца.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: Quick entry

struct QuickWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "quick", provider: SnapshotProvider()) { entry in
            Frame(entry: entry) {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        RoundButton(symbol: "minus", title: tr("Расход"), tint: expense, url: "record?type=expense")
                        RoundButton(symbol: "plus", title: tr("Доход"), tint: income, url: "record?type=income")
                    }
                    HStack(spacing: 8) {
                        RoundButton(symbol: "arrow.left.arrow.right", title: tr("Перевод"), tint: accent, url: "record?type=transfer")
                        RoundButton(symbol: "person.2", title: tr("Долг"), tint: palette[3], url: "quick/debt")
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .configurationDisplayName("Быстрая запись")
        .description("Четыре кнопки: расход, доход, перевод, долг.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: Today

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: SnapshotProvider()) { entry in
            Frame(entry: entry, url: "screen/records") {
                VStack(alignment: .leading, spacing: 4) {
                    Caption(tr("Сегодня потрачено"))
                    Big(text: entry.snapshot.spentToday, color: expense, size: 26)
                    Spacer(minLength: 0)
                    Caption(tr("За месяц"))
                    Text(entry.snapshot.spentMonth).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("Доход \(entry.snapshot.incomeMonth)").font(.system(size: 12)).foregroundStyle(income).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .configurationDisplayName("Сегодня")
        .description("Траты за день и за месяц.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: Forecast

struct ForecastWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "forecast", provider: SnapshotProvider()) { entry in
            Frame(entry: entry, url: "screen/statistics") {
                VStack(alignment: .leading, spacing: 4) {
                    Caption(tr("Прогноз"))
                    Big(text: entry.snapshot.forecast, size: 26)
                    Text(entry.snapshot.forecastNote).font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Caption(tr("Сейчас"))
                    Text(entry.snapshot.balance).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .configurationDisplayName("Прогноз")
        .description("Куда придёт баланс к концу месяца с учётом платежей.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: Payments

struct PaymentsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "payments", provider: SnapshotProvider()) { entry in
            Frame(entry: entry, url: "screen/planned") {
                VStack(alignment: .leading, spacing: 6) {
                    Caption(tr("Ближайшие платежи"))
                    if entry.snapshot.payments.isEmpty {
                        Spacer()
                        Text("Платежей по графику нет").font(.system(size: 13)).foregroundStyle(.secondary)
                        Spacer()
                    } else {
                        ForEach(Array(entry.snapshot.payments.prefix(3).enumerated()), id: \.offset) { _, payment in
                            HStack {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(payment.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                    Text(payment.when).font(.system(size: 11)).foregroundStyle(payment.overdue ? expense : .secondary)
                                }
                                Spacer()
                                Text(payment.amount).font(.system(size: 14, weight: .semibold)).foregroundStyle(payment.income ? income : .primary)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .configurationDisplayName("Платежи")
        .description("Что нужно заплатить в ближайшее время.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: Budgets

struct BudgetsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "budgets", provider: SnapshotProvider()) { entry in
            Frame(entry: entry, url: "screen/budgets") {
                VStack(alignment: .leading, spacing: 7) {
                    Caption(tr("Бюджеты"))
                    if entry.snapshot.budgets.isEmpty {
                        Spacer()
                        Text("Бюджетов нет").font(.system(size: 13)).foregroundStyle(.secondary)
                        Spacer()
                    } else {
                        ForEach(Array(entry.snapshot.budgets.prefix(3).enumerated()), id: \.offset) { _, budget in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(budget.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                    Spacer()
                                    Text(budget.left).font(.system(size: 11)).foregroundStyle(budget.over ? expense : .secondary).lineLimit(1)
                                }
                                ProgressView(value: min(1, max(0, budget.share)))
                                    .tint(budget.over ? expense : palette[budget.color % palette.count])
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .configurationDisplayName("Бюджеты")
        .description("Сколько осталось в бюджетах.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: Plus button

struct AddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "add", provider: SnapshotProvider()) { entry in
            Frame(entry: entry, url: "record?type=expense") {
                VStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 70, height: 70)
                        .background(accent, in: Circle())
                    Text("Новая запись").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .configurationDisplayName("Новая запись")
        .description("Одна кнопка «+»: открывает запись расхода.")
        .supportedFamilies([.systemSmall])
    }
}
