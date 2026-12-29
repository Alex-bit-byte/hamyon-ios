import SwiftUI
import Charts

enum StatisticsPage: String, CaseIterable, Identifiable {
    case balance, spending, flow, report

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balance: tr("Баланс")
        case .spending: tr("Категории")
        case .flow: tr("Обзор")
        case .report: tr("Отчёт")
        }
    }
}

/// Balance trend, spending structure, cash flow and a report table, for a period and a set of accounts.
struct StatisticsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var page = StatisticsPage.spending
    @State private var period = Period(mode: AppSettings.shared.statisticsPeriod)
    /// Empty means the usual set: every account that counts in statistics.
    @State private var accountIDs: Set<UUID> = []
    @State private var showIncome = false
    @State private var openedCategory: CategoryShare?
    @State private var position = ScrollPosition(edge: .top)
    private let settings = AppSettings.shared

    private var book: Book { store.book }
    private var ids: Set<UUID>? { accountIDs.isEmpty ? nil : accountIDs }

    private var pagePicker: some View {
        SettledChoice(tr("Раздел"), selection: $page, options: StatisticsPage.allCases.map { ($0, $0.title) })
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .guideMark(.balancePage, .spendingPage, .flowPage, .reportPage)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if page != .flow { PeriodBar(period: $period).guideMark(.period) }
                switch page {
                case .balance: balancePage
                case .spending: spendingPage
                case .flow: YearOverview(accountIDs: ids).plusLocked(.overview, height: 460)
                case .report: reportPage
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .fadesIn()
            .id(page)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        // Every page starts from its own top. The scroll view itself stays: the pinned choice belongs to it.
        .scrollPosition($position)
        .onChange(of: page) { position.scrollTo(edge: .top) }
        // Always in sight: the overview opens at the current month and would carry it off the screen.
        .safeAreaBar(edge: .top, spacing: 0) { pagePicker }
        .background { AppBackground() }
        // A tap on "Все" of a Home widget opens the matching page.
        .onChange(of: router.statisticsPage, initial: true) { _, requested in
            if let requested { page = requested; router.statisticsPage = nil }
        }
        // The guide leafs through the pages and leaves the usual one open.
        .onChange(of: Guide.shared.step) { old, new in
            if let shown = new?.page { page = shown } else if old?.page != nil { page = .spending }
        }
        .screenTitle(tr("Статистика"))
        .guideScreen(.statistics)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                if page == .spending {
                    Button { settings.spendingAsGrid.toggle() } label: {
                        Image(systemName: settings.spendingAsGrid ? "list.bullet" : "square.grid.2x2")
                    }
                    .accessibilityLabel(settings.spendingAsGrid ? "Показать списком" : "Показать квадратиками")
                }
                #if os(iOS)
                if page == .flow, ScreenTurn.isPhone {
                    Button { ScreenTurn.turn() } label: { Image(systemName: "rotate.right") }
                        .accessibilityLabel("Повернуть экран")
                }
                #endif
                accountMenu
            }
        }
        #if os(iOS)
        // Leaving the overview puts the screen upright again if it was turned for it.
        .onChange(of: page) { old, _ in if old == .flow { ScreenTurn.portrait() } }
        #endif
        .navigationDestination(item: $openedCategory) { share in
            CategoryRecordsView(categoryID: share.category?.id, range: period.range, accountIDs: ids)
        }
    }

    private var accountMenu: some View {
        Menu {
            Button {
                accountIDs = []
            } label: {
                Label("Все счета статистики", systemImage: accountIDs.isEmpty ? "checkmark" : "")
            }
            Divider()
            ForEach(book.sortedAccounts(includeArchived: true)) { account in
                Button {
                    if accountIDs.isEmpty { accountIDs = [account.id] } else { accountIDs.formSymmetricDifference([account.id]) }
                } label: {
                    Label(account.name, systemImage: accountIDs.contains(account.id) ? "checkmark" : "")
                }
            }
        } label: {
            Label("Счета", systemImage: accountIDs.isEmpty ? "wallet.bifold" : "wallet.bifold.fill")
        }
    }

    // MARK: Pages

    private var balancePage: some View {
        let points = book.balanceTrend(in: period, accounts: ids)
        let start = book.totalBalance(at: period.mode == .all ? .distantPast : period.range.start, accounts: ids)
        let end = book.totalBalance(at: min(period.range.end, Date.now.endOfDay), accounts: ids)
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    HeroAmount(caption: tr("Баланс на конец периода"), amount: end, currency: book.baseCurrency)
                    ChangeBadge(current: end, previous: start)
                }
                if points.count > 1 {
                    BalanceChart(points: points).frame(height: 240)
                } else {
                    EmptyHint(title: tr("Мало данных"), message: tr("График появится, когда наберётся несколько дней записей."), icon: "chart.line.uptrend.xyaxis")
                }
            }
            .card()
            if let forecast = book.forecast(to: period.range, accounts: ids) {
                ForecastCard(forecast: forecast, currency: book.baseCurrency)
                SavingsCard(forecast: forecast, currency: book.baseCurrency)
            }
            VStack(spacing: 10) {
                AmountLine(title: tr("В начале периода"), amount: Money.double(start))
                AmountLine(title: tr("Изменение"), amount: Money.double(end - start), tint: end >= start ? Palette.income : Palette.expense)
            }
            .card()
        }
    }

    private var spendingPage: some View {
        let type: RecordType = showIncome ? .income : .expense
        let shares = book.structure(type, in: period.range, accounts: ids)
        let total = book.total(type, in: period.range, accounts: ids)
        let previous = book.total(type, in: period.previous.range, accounts: ids)
        let chartOpen = Entitlements.shared.allowsCategoryChart(period)
        return VStack(alignment: .leading, spacing: 16) {
            SettledChoice(tr("Что показать"), selection: $showIncome, options: [(false, tr("Расходы")), (true, tr("Доходы"))])
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    HeroAmount(caption: showIncome ? tr("Пришло за период") : tr("Потрачено за период"), amount: total, currency: book.baseCurrency)
                    if period.mode != .all { ChangeBadge(current: total, previous: previous, growthIsGood: showIncome) }
                }
                if shares.isEmpty {
                    EmptyHint(title: showIncome ? tr("Доходов нет") : tr("Трат нет"), message: tr("За выбранный период записей нет."), icon: "chart.pie")
                } else {
                    SpendingDonut(shares: shares, currency: book.baseCurrency, limit: 0)
                        .frame(maxWidth: .infinity)
                        .plusLocked(.charts, height: 360, open: chartOpen)
                }
            }
            .card()
            if !shares.isEmpty, settings.spendingAsGrid {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 12) {
                    ForEach(shares) { share in
                        Button { openedCategory = share } label: {
                            VStack(spacing: 8) {
                                IconBadge(icon: share.category?.icon ?? "questionmark",
                                          tint: share.category.map { AppColors.color($0.color) } ?? .gray, size: 44)
                                Text(share.category?.name ?? tr("Без категории"))
                                    .font(.app(.footnote).weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
                                    .frame(height: 34, alignment: .top)
                                Text(Money.format(share.amount, book.baseCurrency))
                                    .font(.app(.subheadline).weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                                Text("\(Int((share.share * 100).rounded())) %")
                                    .font(.app(.caption).weight(.semibold)).foregroundStyle(Palette.note)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 6)
                            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.cardStroke) }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if !shares.isEmpty {
                VStack(spacing: 0) {
                    ForEach(shares) { share in
                        Button { openedCategory = share } label: {
                            HStack(spacing: 12) {
                                IconBadge(icon: share.category?.icon ?? "questionmark", tint: share.category.map { AppColors.color($0.color) } ?? .gray)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(share.category?.name ?? tr("Без категории")).lineLimit(1)
                                        Spacer()
                                        Text(Money.format(share.amount, book.baseCurrency)).fontWeight(.semibold).monospacedDigit()
                                    }
                                    ProgressBar(value: share.share, warnAt: 2, tint: share.category.map { AppColors.color($0.color) } ?? .gray)
                                }
                                Text("\(Int((share.share * 100).rounded())) %")
                                    .font(.app(.caption).weight(.semibold)).foregroundStyle(Palette.note).frame(width: 40, alignment: .trailing)
                                Image(systemName: "chevron.right").font(.app(.caption).weight(.bold)).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if share.id != shares.last?.id { Divider() }
                    }
                }
                .card()
            }
        }
    }

    private var reportPage: some View {
        let current = period.range
        let previous = period.previous.range
        let incomeRows = reportRows(.income, current: current, previous: previous)
        let expenseRows = reportRows(.expense, current: current, previous: previous)
        return VStack(alignment: .leading, spacing: 16) {
            IncomeExpenseChart(points: book.cashFlow(in: period, accounts: ids), mode: period.mode, byMonth: period.flowsByMonth)
                .plusLocked(.charts, height: 380)
            reportTable(title: tr("Доходы"), rows: incomeRows, type: .income)
            reportTable(title: tr("Расходы"), rows: expenseRows, type: .expense)
            if period.mode != .all {
                Text("Проценты сравнивают с таким же периодом раньше: (сейчас − тогда) ÷ тогда.")
                    .font(.app(.footnote)).foregroundStyle(Palette.note)
            }
        }
    }

    private struct ReportRow: Identifiable {
        let category: Category?
        let current: Minor
        let previous: Minor
        var id: UUID? { category?.id }
    }

    private func reportRows(_ type: RecordType, current: DateRange, previous: DateRange) -> [ReportRow] {
        let now = book.structure(type, in: current, accounts: ids)
        let before = book.structure(type, in: previous, accounts: ids)
        var keys: [UUID?] = now.map { $0.category?.id }
        for share in before where !keys.contains(share.category?.id) { keys.append(share.category?.id) }
        return keys.map { key in
            ReportRow(category: book.category(key),
                      current: now.first { $0.category?.id == key }?.amount ?? 0,
                      previous: before.first { $0.category?.id == key }?.amount ?? 0)
        }
    }

    private func reportTable(title: String, rows: [ReportRow], type: RecordType) -> some View {
        let total = rows.reduce(Minor(0)) { $0 + $1.current }
        let previousTotal = rows.reduce(Minor(0)) { $0 + $1.previous }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).headingFont()
                Spacer()
                if period.mode != .all { ChangeBadge(current: total, previous: previousTotal, growthIsGood: type == .income) }
                MoneyText(amount: total, currency: book.baseCurrency, type: type)
            }
            if rows.isEmpty {
                Text("Нет записей").foregroundStyle(Palette.note)
            }
            ForEach(rows) { row in
                HStack(spacing: 10) {
                    IconBadge(icon: row.category?.icon ?? "questionmark", tint: row.category.map { AppColors.color($0.color) } ?? .gray, size: 28)
                    Text(row.category?.name ?? tr("Без категории")).lineLimit(1)
                    Spacer()
                    if period.mode != .all { ChangeBadge(current: row.current, previous: row.previous, growthIsGood: type == .income) }
                    Text(Money.format(row.current, book.baseCurrency)).monospacedDigit().frame(minWidth: 90, alignment: .trailing)
                }
                .font(.app(.subheadline))
            }
        }
        .card()
    }
}

/// Income and expenses as two lines over the period, one point a day (or a month, for a year), with axes.
private struct IncomeExpenseChart: View {
    let points: [FlowPoint]
    let mode: PeriodMode
    let byMonth: Bool
    @Environment(Store.self) private var store

    private var hasData: Bool { points.contains { $0.income > 0 || $0.expense > 0 } }

    var body: some View {
        let income = points.reduce(Minor(0)) { $0 + $1.income }
        let expense = points.reduce(Minor(0)) { $0 + $1.expense }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Доходы и расходы").headingFont()
                Spacer()
                legend(tr("Доходы"), Palette.income)
                legend(tr("Расходы"), Palette.expense)
            }
            if hasData {
                Chart {
                    // The horizontal axis sits on zero.
                    RuleMark(y: .value("Ноль", 0))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .foregroundStyle(.secondary.opacity(0.55))
                    ForEach(points) { point in
                        LineMark(x: .value("Дата", point.start, unit: byMonth ? .month : .day),
                                 y: .value("Сумма", Money.double(point.income)), series: .value("Ряд", tr("Доходы")))
                            .foregroundStyle(by: .value("Тип", tr("Доходы")))
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Дата", point.start, unit: byMonth ? .month : .day),
                                 y: .value("Сумма", Money.double(point.expense)), series: .value("Ряд", tr("Расходы")))
                            .foregroundStyle(by: .value("Тип", tr("Расходы")))
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                        if points.count <= 31 {
                            PointMark(x: .value("Дата", point.start, unit: byMonth ? .month : .day), y: .value("Сумма", Money.double(point.income)))
                                .foregroundStyle(Palette.income).symbolSize(points.count > 14 ? 14 : 30)
                            PointMark(x: .value("Дата", point.start, unit: byMonth ? .month : .day), y: .value("Сумма", Money.double(point.expense)))
                                .foregroundStyle(Palette.expense).symbolSize(points.count > 14 ? 14 : 30)
                        }
                    }
                }
                .chartForegroundStyleScale([tr("Доходы"): Palette.income, tr("Расходы"): Palette.expense])
                .chartLegend(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel { if let number = value.as(Double.self) { Text(Money.compact(Minor(number * 100))).foregroundStyle(Palette.note) } }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: byMonth ? 6 : 5)) {
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel(format: axisFormat).foregroundStyle(Palette.note)
                    }
                }
                // The vertical axis: a line along the left edge of the plot.
                .chartPlotStyle { plot in
                    plot.overlay(alignment: .leading) { Rectangle().fill(Color.secondary.opacity(0.55)).frame(width: 1) }
                }
                // Wider than the screen: swipe along it instead of squeezing a long period in.
                .chartScrollableAxes(.horizontal)
                .chartXVisibleDomain(length: visibleLength)
                .chartScrollPosition(initialX: initialX)
                .frame(height: 200)
                .accessibilityLabel("График доходов и расходов")
                if scrolls {
                    Text("Листайте график вправо и влево")
                        .font(.app(.caption)).foregroundStyle(Palette.note)
                }
                HStack {
                    Text("Итого").foregroundStyle(Palette.note)
                    Spacer()
                    MoneyText(amount: income, currency: store.book.baseCurrency, type: .income)
                    Text("·").foregroundStyle(.tertiary)
                    MoneyText(amount: expense, currency: store.book.baseCurrency, type: .expense)
                }
                .font(.app(.subheadline))
            } else {
                EmptyHint(title: tr("Пока пусто"), message: tr("График появится, когда за период будут записи."), icon: "chart.bar")
            }
        }
        .card()
    }

    /// How much of the period shows at once, in seconds: half a year, two weeks, or the whole week.
    private var visibleLength: TimeInterval {
        let day: TimeInterval = 86_400
        if byMonth { return 183 * day }
        return (mode == .week ? 7 : 15) * day
    }

    private var scrolls: Bool {
        guard let first = points.first, let last = points.last else { return false }
        let unit: TimeInterval = byMonth ? 31 * 86_400 : 86_400
        return last.start.timeIntervalSince(first.start) + unit > visibleLength + 1
    }

    /// Opens on the latest stretch up to today (or the end of a past period).
    private var initialX: Date {
        guard let first = points.first?.start, let last = points.last?.start else { return .now }
        let end = min(max(Date.now, first), last)
        return max(first, end.addingTimeInterval(-visibleLength + (byMonth ? 31 : 1) * 86_400))
    }

    private var axisFormat: Date.FormatStyle {
        let style = Date.FormatStyle().locale(Language.shared.locale)
        if byMonth { return style.month(.abbreviated) }
        return mode == .week ? style.weekday(.abbreviated) : style.day()
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).font(.app(.caption)).foregroundStyle(Palette.note)
        }
    }
}

/// The records behind one slice of the spending chart.
struct CategoryRecordsView: View {
    let categoryID: UUID?
    let range: DateRange
    let accountIDs: Set<UUID>?
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let book = store.book
        let ids = accountIDs ?? book.statsAccountIDs
        let records = book.records
            .filter { record in
                record.type != .transfer && range.contains(record.date) && ids.contains(record.accountID)
                    && book.rootCategory(record.categoryID)?.id == categoryID
            }
            .sorted { $0.date > $1.date }
        List {
            ForEach(book.groupedByDay(records), id: \.day) { day in
                ListSection(day.day.dayTitle) {
                    ForEach(day.records) { record in
                        Button { router.open(record, in: book) } label: { RecordRow(record: record, book: book) }
                            .buttonStyle(.plain)
                    }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(book.category(categoryID)?.name ?? tr("Без категории"))
        .inlineTitle()
    }
}

/// Where the balance is heading by the end of the period, if everyday spending goes on as usual.
struct ForecastCard: View {
    let forecast: BalanceForecast
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                HeroAmount(caption: tr("К концу периода останется"), amount: forecast.end, currency: currency)
                ChangeBadge(current: forecast.end, previous: forecast.now)
            }
            Text("Баланс, плановые платежи, записи с будущей датой, кредиты и долги до конца периода и обычные траты в темпе последних 30 дней (без плановых платежей, долгов, кредитов и вкладов в цели). Дней до конца: \(forecast.daysLeft).")
                .font(.app(.footnote))
                .foregroundStyle(Palette.note)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// How much can be put aside for goals: the balance minus everything that is already spoken for, and a share of what is left.
struct SavingsCard: View {
    let forecast: BalanceForecast
    let currency: String
    /// "Can be put aside" for a day, a week or all that is left of the period.
    @State private var days = Int.max

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Сколько можно отложить на цели", systemImage: "flag.fill").headingFont()
            VStack(spacing: 8) {
                line(tr("На счетах"), forecast.now, tint: .primary)
                if forecast.loans != 0 { line(tr("Кредиты"), forecast.loans, tint: Palette.expense, signed: true) }
                if forecast.debts != 0 { line(tr("Долги"), forecast.debts, tint: Palette.expense, signed: true) }
                if forecast.budgets != 0 { line(tr("Бюджеты"), forecast.budgets, tint: Palette.expense, signed: true) }
                if forecast.plannedOutside != 0 {
                    line(tr("Плановые платежи вне бюджетов"), forecast.plannedOutside,
                         tint: forecast.plannedOutside < 0 ? Palette.expense : Palette.income, signed: true)
                }
                if forecast.scheduled != 0 {
                    line(tr("Записи с будущей датой"), forecast.scheduled,
                         tint: forecast.scheduled < 0 ? Palette.expense : Palette.income, signed: true)
                }
                if forecast.uncovered != 0 { line(tr("Остальные траты вне бюджетов"), forecast.uncovered, tint: Palette.expense, signed: true) }
            }
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text("Остаток").foregroundStyle(Palette.note)
                Spacer()
                Text(Money.format(forecast.remainder, currency))
                    .fontWeight(.semibold).monospacedDigit()
                    .foregroundStyle(forecast.remainder < 0 ? Palette.expense : .primary)
            }
            if forecast.savings > 0 {
                SegmentedChoice(tr("Срок"), selection: $days, options: [(1, tr("В день")), (7, tr("В неделю")), (Int.max, tr("За месяц"))])
                HStack(alignment: .firstTextBaseline) {
                    Text("Можно отложить").font(.app(.headline))
                    Spacer()
                    Text(Money.format(forecast.savings(days: days), currency))
                        .font(.app(.title2).weight(.bold)).monospacedDigit().foregroundStyle(Palette.income)
                }
                Text("Это \(Int((BalanceForecast.savingsShare * 100).rounded())) % остатка: остальное остаётся запасом на непредвиденное.")
                    .font(.app(.footnote)).foregroundStyle(Palette.note)
            } else {
                Text("Откладывать пока нечего: платежи, долги и бюджеты уже больше остатка на счетах.")
                    .font(.app(.footnote)).foregroundStyle(Palette.expense)
            }
            Text("В бюджеты входят плановые платежи, которые лежат внутри них, поэтому они не показаны отдельно и не считаются дважды. Доходы вне плановых платежей и деньги, которые должны вам, не учитываются.")
                .font(.app(.footnote)).foregroundStyle(Palette.note)
        }
        .card()
        .accessibilityElement(children: .contain)
    }

    private func line(_ title: String, _ amount: Minor, tint: Color, signed: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(Palette.note)
            Spacer()
            Text(Money.format(amount, currency, sign: signed)).fontWeight(.semibold).monospacedDigit().foregroundStyle(tint)
        }
    }
}
