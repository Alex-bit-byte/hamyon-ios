import SwiftUI
import Charts

/// Home: the total, the accounts as tiles, then the chosen widgets.
struct DashboardView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var addingAccount = false
    @State private var paywall: PlusFeature?
    @State private var editingWidgets = false

    private var book: Book { store.book }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HeroAmount(caption: "Общий баланс", amount: book.totalBalance(), currency: book.baseCurrency, privacyToggle: true)
                    .padding(.horizontal, 4)
                accountsGrid
                ForEach(book.widgets) { widget in
                    WidgetCard(widget: widget)
                }
                Button { editingWidgets = true } label: {
                    Label("Настроить главную", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.cardStroke) }
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
            }
            .padding(16)
            .padding(.bottom, 70)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .pullToAddRecord()
        .background { AppBackground() }
        .navigationTitle("Главная")
        .inlineTitle()
        .toolbar { HomeToolbar() }
        .addRecordButton()
        .navigationDestination(for: UUID.self) { AccountDetailView(accountID: $0) }
        .navigationDestination(for: NotificationsRoute.self) { _ in NotificationsView() }
        .entryPanel(isPresented: $addingAccount, height: 640) {
            AccountForm(account: nil).appAppearance()
        }
        .paywall($paywall)
        .entryPanel(isPresented: $editingWidgets, height: 600) {
            WidgetSettings().appAppearance()
        }
    }

    /// Two tiles side by side on the iPhone, wider tiles on the Mac.
    private var tileWidth: CGFloat {
        #if os(macOS)
        200
        #else
        150
        #endif
    }

    /// Width of the area the tiles live in: on a wide screen (iPad, an open iPhone Duo) the tiles get more room,
    /// so an account name is not cut short beside plenty of free space.
    @State private var gridWidth: CGFloat = 0
    private var tileMinimum: CGFloat { gridWidth > 600 ? max(tileWidth, 190) : tileWidth }

    private var accountsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileMinimum), spacing: 12)], spacing: 12) {
            ForEach(book.sortedAccounts()) { account in
                NavigationLink(value: account.id) {
                    AccountTile(account: account, balance: book.balance(of: account.id))
                }
                .buttonStyle(.plain)
            }
            Button { Entitlements.shared.attempt(.accounts, in: book, paywall: { paywall = $0 }) { addingAccount = true } } label: {
                VStack(spacing: 8) {
                    Image(systemName: "plus").font(.title2.weight(.semibold))
                    Text("Счёт").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, minHeight: 96)
                .background(Palette.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Palette.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Добавить счёт")
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
    }
}

struct AccountTile: View {
    let account: Account
    let balance: Minor

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 30)
                Text(account.name).font(.adaptive(.subheadline.weight(.semibold), mac: .system(size: 16, weight: .semibold))).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                if account.excludedFromStats {
                    Image(systemName: "eye.slash").font(.caption).foregroundStyle(.tertiary)
                        .accessibilityLabel("Не в статистике")
                }
            }
            Text(Money.format(balance, account.currency))
                .font(.adaptive(.title3.weight(.bold), mac: .system(size: 24, weight: .bold)).monospacedDigit())
                .foregroundStyle(balance < 0 ? Palette.expense : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .padding(.leading, 6) // room for the colour bar
        .card(padding: 16)
        // The account's colour as a short bar inside the card, clear of its rounded edge.
        .overlay(alignment: .leading) {
            Capsule()
                .fill(AppColors.color(account.color))
                .frame(width: 4)
                .padding(.vertical, 18)
                .padding(.leading, 9)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One card on the home screen.
struct WidgetCard: View {
    let widget: DashboardWidget
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    private var book: Book { store.book }
    private var month: Period { Period(mode: .month) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(widget.title, systemImage: widget.icon).headingFont()
                Spacer()
                if let target {
                    Button("Все") {
                        switch widget {
                        case .planned: router.open(section: .planned)
                        case .budgets: router.open(section: .budgets)
                        case .goals: router.open(section: .goals)
                        case .balanceTrend: router.openStatistics(.balance)
                        case .spending: router.openStatistics(.spending)
                        default: router.tab = target
                        }
                    }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.accent)
                        .font(.subheadline.weight(.semibold))
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var target: AppTab? {
        switch widget {
        case .lastRecords: .records
        case .balanceTrend, .spending, .cashFlow: .statistics
        case .planned, .budgets, .goals: .planning
        }
    }

    @ViewBuilder private var content: some View {
        switch widget {
        case .balanceTrend: balanceTrend
        case .lastRecords: lastRecords
        case .spending: spending
        case .cashFlow: cashFlow
        case .planned: plannedList
        case .budgets: budgetList
        case .goals: goalList
        }
    }

    private var balanceTrend: some View {
        let points = book.balanceTrend(in: Period(mode: .month))
        let previous = book.totalBalance(at: month.range.start)
        let now = book.totalBalance()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Money.format(now, book.baseCurrency)).font(.title2.weight(.bold).monospacedDigit())
                ChangeBadge(current: now, previous: previous)
            }
            Text("С начала месяца").font(.caption).foregroundStyle(.secondary)
            if let forecast = book.forecast(to: month.range) {
                Text("К концу месяца останется ≈ \(Money.format(forecast.end, book.baseCurrency))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(forecast.end < 0 ? Palette.expense : Palette.chart)
                if forecast.daysLeft > 0, forecast.savings > 0 {
                    Text("Можно отложить на цели ≈ \(Money.format(forecast.savings, book.baseCurrency))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            BalanceChart(points: points).frame(height: 140)
        }
    }

    @ViewBuilder private var lastRecords: some View {
        let records = Array(book.records.sorted { $0.date > $1.date }.prefix(5))
        if records.isEmpty {
            EmptyHint(title: "Записей пока нет", message: "Нажмите «+», чтобы записать первый расход или доход.", icon: "square.and.pencil")
        } else {
            VStack(spacing: 10) {
                ForEach(records) { record in
                    Button { router.open(record, in: book) } label: { RecordRow(record: record, book: book) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private var spending: some View {
        let shares = book.structure(.expense, in: month.range)
        if shares.isEmpty {
            EmptyHint(title: "В этом месяце трат нет", message: "Здесь появится, на что уходят деньги.", icon: "chart.pie")
        } else {
            SpendingDonut(shares: shares, currency: book.baseCurrency, limit: 5)
        }
    }

    private var cashFlow: some View {
        let income = book.total(.income, in: month.range)
        let expense = book.total(.expense, in: month.range)
        return VStack(alignment: .leading, spacing: 10) {
            FlowLine(title: "Пришло", amount: income, total: max(income, expense), tint: Palette.income, currency: book.baseCurrency)
            FlowLine(title: "Ушло", amount: expense, total: max(income, expense), tint: Palette.expense, currency: book.baseCurrency)
            HStack {
                Text("Разница").foregroundStyle(.secondary)
                Spacer()
                MoneyText(amount: income - expense, currency: book.baseCurrency)
            }
        }
    }

    @ViewBuilder private var plannedList: some View {
        let upcoming = book.planned
            .compactMap { payment in book.nextDate(of: payment).map { (payment, $0) } }
            .sorted { $0.1 < $1.1 }
            .prefix(4)
        if upcoming.isEmpty {
            EmptyHint(title: "Нет плановых платежей", message: "Добавьте аренду, связь или зарплату во вкладке «Планы».", icon: "calendar.badge.plus")
        } else {
            VStack(spacing: 10) {
                ForEach(Array(upcoming), id: \.0.id) { payment, date in
                    PlannedRow(payment: payment, date: date, book: book)
                }
            }
        }
    }

    @ViewBuilder private var budgetList: some View {
        if book.budgets.isEmpty {
            EmptyHint(title: "Бюджетов нет", message: "Задайте лимит на месяц для продуктов, кафе или всего сразу.", icon: "gauge.with.dots.needle.33percent")
        } else {
            VStack(spacing: 14) {
                ForEach(book.budgets.prefix(4)) { budget in
                    BudgetSummary(budget: budget, status: book.status(of: budget), currency: book.baseCurrency, categories: book.budgetCategories(budget))
                }
            }
        }
    }

    @ViewBuilder private var goalList: some View {
        let goals = book.goals.filter { $0.state == .active }
        if goals.isEmpty {
            EmptyHint(title: "Целей нет", message: "Копите на что-то? Заведите цель во вкладке «Планы».", icon: "flag")
        } else {
            VStack(spacing: 14) {
                ForEach(goals.prefix(3)) { GoalSummary(goal: $0, currency: book.baseCurrency) }
            }
        }
    }
}

/// "▲ 12 %" against the previous period, green when the value grew.
struct ChangeBadge: View {
    let current: Minor
    let previous: Minor
    /// For spending, growth is bad and shows red.
    var growthIsGood = true

    var body: some View {
        if let change = Book.change(current: current, previous: previous), change.isFinite {
            let up = change >= 0
            let good = up == growthIsGood
            Label("\(abs(change).formatted(.number.precision(.fractionLength(0...1)))) %", systemImage: up ? "arrow.up" : "arrow.down")
                .font(.caption.weight(.bold))
                .foregroundStyle(good ? Palette.income : Palette.expense)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background((good ? Palette.income : Palette.expense).opacity(0.14), in: Capsule())
                .accessibilityLabel("\(up ? "Больше" : "Меньше") на \(Int(abs(change).rounded())) процентов, чем в прошлом периоде")
        }
    }
}

struct FlowLine: View {
    let title: String
    let amount: Minor
    let total: Minor
    let tint: Color
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).foregroundStyle(.secondary)
                Spacer()
                Text(Money.format(amount, currency)).fontWeight(.semibold).monospacedDigit()
            }
            ProgressBar(value: total > 0 ? Double(amount) / Double(total) : 0, warnAt: 2, tint: tint)
        }
    }
}

struct BalanceChart: View {
    let points: [BalancePoint]

    var body: some View {
        Chart(points) { point in
            AreaMark(x: .value("Дата", point.date), y: .value("Баланс", Money.double(point.balance)))
                .foregroundStyle(LinearGradient(colors: [Palette.chart.opacity(0.35), Palette.chart.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Дата", point.date), y: .value("Баланс", Money.double(point.balance)))
                .foregroundStyle(Palette.chart)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                .interpolationMethod(.monotone)
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel { if let number = value.as(Double.self) { Text(Money.compact(Minor(number * 100))) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU")))
            }
        }
        .accessibilityLabel("График баланса")
    }
}

/// A ring of categories with the biggest ones listed beside it.
struct SpendingDonut: View {
    let shares: [CategoryShare]
    let currency: String
    var limit = 6

    var body: some View {
        let shown = Array(shares.prefix(limit))
        let rest = shares.dropFirst(limit).reduce(Minor(0)) { $0 + $1.amount }
        let total = shares.reduce(Minor(0)) { $0 + $1.amount }
        // A limit of 0 is the ring alone, for screens that list the categories themselves.
        if limit == 0 {
            ring(total: total).frame(width: 220, height: 220)
        } else {
            ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 20) { ring(total: total).frame(width: 170, height: 170); legend(shown, rest: rest, total: total) }
            VStack(spacing: 16) { ring(total: total).frame(width: 190, height: 190); legend(shown, rest: rest, total: total) }
            }
        }
    }

    private func ring(total: Minor) -> some View {
        Chart(shares) { share in
            SectorMark(angle: .value("Сумма", Money.double(share.amount)), innerRadius: .ratio(0.62), angularInset: 1.5)
                .cornerRadius(4)
                .foregroundStyle(share.category.map { AppColors.color($0.color) } ?? .gray)
        }
        .chartBackground { _ in
            VStack(spacing: 2) {
                Text("Всего").font(.caption).foregroundStyle(.secondary)
                Text(Money.format(total, currency)).font(.subheadline.weight(.bold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 30)
            }
        }
        .accessibilityLabel("Структура расходов")
    }

    private func legend(_ shown: [CategoryShare], rest: Minor, total: Minor) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(shown) { share in
                HStack(spacing: 8) {
                    IconBadge(icon: share.category?.icon ?? "questionmark", tint: share.category.map { AppColors.color($0.color) } ?? .gray, size: 26)
                    Text(share.category?.name ?? "Без категории").lineLimit(1)
                    Spacer(minLength: 6)
                    Text("\(Int((share.share * 100).rounded())) %").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(Money.format(share.amount, currency)).fontWeight(.semibold).monospacedDigit().lineLimit(1)
                }
                .font(.subheadline)
            }
            if rest > 0 {
                HStack {
                    Text("Остальное").foregroundStyle(.secondary)
                    Spacer()
                    Text(Money.format(rest, currency)).fontWeight(.semibold).monospacedDigit()
                }
                .font(.subheadline)
            }
        }
    }
}

/// Which widgets the home screen shows, and in what order.
struct WidgetSettings: View {
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var widgets: [DashboardWidget] = []

    var body: some View {
        FormChrome {
            List {
                Section("На главной") {
                    ForEach(widgets) { widget in
                        HStack {
                            Label(widget.title, systemImage: widget.icon)
                            Spacer()
                            Button { widgets.removeAll { $0 == widget } } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(Palette.expense)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Убрать \(widget.title)")
                        }
                    }
                    .onMove { widgets.move(fromOffsets: $0, toOffset: $1) }
                }
                .cardRows()
                let hidden = DashboardWidget.allCases.filter { !widgets.contains($0) }
                if !hidden.isEmpty {
                    Section("Можно добавить") {
                        ForEach(hidden) { widget in
                            Button { widgets.append(widget) } label: {
                                HStack {
                                    Label(widget.title, systemImage: widget.icon).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(Palette.income)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .cardRows()
                }
            }
            .appListStyle()
            .formChrome("Главная") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Готово") { store.setWidgets(widgets); close() }
            }
            .onAppear { widgets = store.book.widgets }
        }
    }
}


#if os(iOS)
/// Pulling a screen down past a threshold and letting go runs `action` (a new record, a new budget...), as if "+" was tapped.
private struct PullToAdd: ViewModifier {
    let action: () -> Void
    @State private var pull: CGFloat = 0
    @State private var armed = false
    @State private var dragging = false
    /// Whether this scroll view reports when a finger is on it. Lists do not, so for them letting go is
    /// seen as the pull falling back from its highest point.
    @State private var phaseSeen = false
    @State private var peak: CGFloat = 0
    private let threshold: CGFloat = 85

    func body(content: Content) -> some View {
        content
            // A short list does not bounce by itself, and then there is nothing to pull.
            .scrollBounceBehavior(.always)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, -(geometry.contentOffset.y + geometry.contentInsets.top))
            } action: { _, new in
                pull = new
                if new >= threshold, dragging || !phaseSeen { armed = true } else if new < 8 { armed = false }
                if armed { peak = max(peak, new) } else { peak = 0 }
                if armed, !phaseSeen, new < peak - 14 {
                    armed = false
                    peak = 0
                    action()
                }
            }
            .onScrollPhaseChange { old, new in
                dragging = new == .interacting
                if dragging { phaseSeen = true }
                // Let go while armed: open the form.
                if old == .interacting, new != .interacting, armed {
                    armed = false
                    action()
                }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: armed) { _, now in now }
            .overlay(alignment: .top) {
                // An arrow while pulling; the plus once letting go will open the form.
                Image(systemName: armed ? "plus" : "arrow.down")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.primary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 46, height: 46)
                    .glassEffect(.regular, in: Circle())
                    .scaleEffect(armed ? 1.12 : 0.6 + 0.4 * min(1, pull / threshold))
                    .opacity(min(1, pull / (threshold * 0.6)))
                    .padding(.top, 8)
                    .allowsHitTesting(false)
                    .animation(.snappy(duration: 0.15), value: armed)
            }
    }
}
#endif

#if os(iOS)
private struct PullToAddRecord: ViewModifier {
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        content.modifier(PullToAdd { router.newRecord(accountID: nil) })
    }
}
#endif

extension View {
    /// Pull down on the iPhone to start a new record.
    @ViewBuilder func pullToAddRecord() -> some View {
        #if os(iOS)
        modifier(PullToAddRecord())
        #else
        self
        #endif
    }

    /// Pull down on the iPhone to add something on this screen (a budget, a goal...).
    @ViewBuilder func pullToAdd(_ action: @escaping () -> Void) -> some View {
        #if os(iOS)
        modifier(PullToAdd(action: action))
        #else
        self
        #endif
    }
}
