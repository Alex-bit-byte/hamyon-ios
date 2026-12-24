import SwiftUI
import UniformTypeIdentifiers
import Charts

/// How far the home list is scrolled, for the coloured panel and the bar over it.
@Observable final class HomeScroll {
    /// Stands still once the panel is long gone: a longer scroll then redraws nothing.
    private(set) var offset: CGFloat = 0
    /// The panel's colour is under the buttons.
    private(set) var underPanel = true
    /// The real position, for sums only: nothing is redrawn after it.
    @ObservationIgnored private(set) var position: CGFloat = 0
    var heroHeight: CGFloat = 110
    var topInset: CGFloat = 100
    /// Where the total and the date are on screen with the list at rest: the two ends of the total's way.
    var amountRest = CGRect.zero
    var dateFrame = CGRect.zero

    /// 1 at the top; the panel has faded out after 90 points.
    var visibility: CGFloat { min(1, max(0, 1 - offset / 90)) }

    func move(to value: CGFloat) {
        position = value
        let near = min(value, 400)
        if near != offset { offset = near }
        if (visibility > 0.5) != underPanel { underPanel.toggle() }
    }
}

private struct HeroFade: ViewModifier {
    let scroll: HomeScroll

    func body(content: Content) -> some View { content.opacity(scroll.visibility) }
}

private struct HeroPanel: View {
    let scroll: HomeScroll

    var body: some View {
        HeroBackdrop()
            // Grows while the list is pulled down, so the total never slides out from under it.
            .frame(height: scroll.topInset + scroll.heroHeight + max(0, -scroll.offset))
            .offset(y: -max(0, scroll.offset))
            .opacity(scroll.visibility)
            .ignoresSafeArea(edges: [.top, .horizontal])
    }
}

#if os(iOS)
/// The total on its way up: it scrolls with the list, shrinking, and stays between the date and the buttons.
private struct FlyingAmount: View {
    let scroll: HomeScroll
    let amount: Minor
    let currency: String

    var body: some View {
        GeometryReader { area in
            let rest = scroll.amountRest, date = scroll.dateFrame
            if rest.width > 0, date.width > 0 {
                let origin = area.frame(in: .global).origin
                // The room left between the date and the buttons (134 wide, 16 from the edge).
                let left = date.maxX + 8, right = origin.x + area.size.width - 16 - 134 - 8
                let way = max(1, rest.midY - date.midY)
                let part = min(1, max(0, scroll.offset / way))
                let scale = 1 + (min(0.4, max(0, right - left) / rest.width) - 1) * part
                let x = rest.midX + ((left + right) / 2 - rest.midX) * part
                let y = max(date.midY, rest.midY - scroll.offset)
                // The panel's ink on it, the usual ink once the panel has faded.
                let ink = Color.primary.mix(with: AppTheme.shared.shownColor.heroInk, by: scroll.visibility)
                SplitAmount(amount: amount, currency: currency, color: ink, minor: ink.opacity(0.75))
                    .frame(width: rest.width)
                    .scaleEffect(scale)
                    .position(x: x - origin.x, y: y - origin.y)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Behind the date and the buttons: the very colour the panel has there at this moment (its own top slice over
/// the screen colour), so the list slides under it and no edge shows while the panel fades.
private struct HeroBar: View {
    let scroll: HomeScroll

    var body: some View {
        ZStack(alignment: .top) {
            Color.screenTop
            HeroBackdrop()
                .frame(height: scroll.topInset + scroll.heroHeight + max(0, -scroll.offset))
                .offset(y: -max(0, scroll.offset))
                .opacity(scroll.visibility)
        }
        .frame(height: scroll.topInset + 10, alignment: .top)
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .ignoresSafeArea(edges: [.top, .horizontal])
        .allowsHitTesting(false)
    }
}
#endif

#if os(iOS)
/// Apart from the bar, so its colour changing with the scroll does not build the buttons again.
private struct HomeDate: View {
    let scroll: HomeScroll
    let today: String

    var body: some View {
        Text(today)
            .font(.app(size: 16, weight: .semibold))
            .foregroundStyle(Color.primary.mix(with: AppTheme.shared.shownColor.heroInk, by: scroll.visibility))
            .fixedSize()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { scroll.dateFrame = $0 }
    }
}
#endif

/// The date and the buttons: white over the panel, the usual bar once it has faded.
private struct HomeBar: ViewModifier {
    let scroll: HomeScroll
    let today: String

    func body(content: Content) -> some View {
        // The white panel needs no white buttons: the usual ones read on it.
        let onPanel = scroll.underPanel && AppTheme.shared.shownColor != .white
        content
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    HomeDate(scroll: scroll, today: today)
                }
                .sharedBackgroundVisibility(.hidden)
                #endif
                HomeToolbar(onColor: onPanel)
            }
            #if os(iOS)
            // The bar itself stays clear; HeroBar is the colour behind it.
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            // White status bar and buttons while the coloured panel is under them.
            .toolbarColorScheme(onPanel ? .dark : nil, for: .navigationBar)
            .scrollEdgeEffectHidden(true, for: .top)
            #endif
    }
}

/// Home: the total, the accounts as tiles, then the chosen widgets.
struct DashboardView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var addingAccount = false
    @State private var paywall: PlusFeature?
    @State private var editingWidgets = false

    private var book: Book { store.book }

    /// Where the list is scrolled to. `body` only passes it on and never reads it: otherwise every frame of a
    /// scroll would work out the balance, the month's line and the forecast again.
    @State private var scroll = HomeScroll()

    private var today: String {
        let text = Date.now.formatted(.dateTime.weekday(.abbreviated).day().month(.wide).locale(Locale(identifier: "ru_RU")))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Общий баланс").font(.app(size: 13)).foregroundStyle(AppTheme.shared.shownColor.heroInk.opacity(0.82))
                    SplitAmount(amount: book.totalBalance(), currency: book.baseCurrency)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                            // Taken at rest only; a new size (another sum, a turned screen) is taken at once.
                            if abs(scroll.position) < 0.5 || frame.size != scroll.amountRest.size {
                                scroll.amountRest = frame.offsetBy(dx: 0, dy: scroll.position)
                            }
                        }
                        #if os(iOS)
                        // Drawn by FlyingAmount over the bar; this one keeps the place and speaks to VoiceOver.
                        .opacity(0.001)
                        #endif
                }
                .padding(.horizontal, 6)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(HeroFade(scroll: scroll))
                .accessibilityElement(children: .combine)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.heroHeight = $0 }
                blocks
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 70)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, value in scroll.move(to: value) }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { _, value in if value > 0 { scroll.topInset = value } }
        #if os(iOS)
        .overlay(alignment: .top) { HeroBar(scroll: scroll) }
        .overlay { FlyingAmount(scroll: scroll, amount: book.totalBalance(), currency: book.baseCurrency) }
        #endif
        .pullToAddRecord()
        .background(alignment: .top) { HeroPanel(scroll: scroll) }
        .background { AppBackground() }
        .navigationTitle("")
        .inlineTitle()
        .modifier(HomeBar(scroll: scroll, today: today))
        .addRecordButton()
        .navigationDestination(for: UUID.self) { AccountDetailView(accountID: $0) }
        .navigationDestination(for: NotificationsRoute.self) { _ in NotificationsView() }
        .entryPanel(isPresented: $addingAccount, height: 640) {
            AccountScreen(account: nil).appAppearance()
        }
        .modifier(FrequentPanelsHost())
        .paywall($paywall)
        .entryPanel(isPresented: $editingWidgets, height: 600) {
            WidgetSettings().appAppearance()
        }
    }

    @ViewBuilder private var blocks: some View {
        if book.widgets.contains(.balanceTrend) {
            HomeCarousel()
        }
        ForecastStrip(book: book)
        accountsGrid
        // The carousel is always at the top.
        ForEach(DashboardWidget.home(book.widgets, frequentAt: AppSettings.shared.frequentPlace).filter { $0 != .balanceTrend }) { widget in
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
    @State private var draggedAccount: UUID?
    @State private var gridWidth: CGFloat = 0
    private var tileMinimum: CGFloat { gridWidth > 600 ? max(tileWidth, 190) : tileWidth }

    private var accountsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: tileMinimum), spacing: 10)], spacing: 10) {
            ForEach(book.sortedAccounts()) { account in
                NavigationLink(value: account.id) {
                    AccountTile(account: account, balance: book.balance(of: account.id))
                }
                .buttonStyle(.plain)
                // Hold and drag to reorder, as the Planning tiles.
                .onDrag {
                    draggedAccount = account.id
                    return NSItemProvider(object: account.id.uuidString as NSString)
                }
                .onDrop(of: [.text], delegate: AccountDropDelegate(target: account.id, order: book.sortedAccounts().map(\.id), dragged: $draggedAccount) { order in
                    withAnimation { store.moveAccounts(order) }
                })
            }
            Button { Entitlements.shared.attempt(.accounts, in: book, paywall: { paywall = $0 }) { addingAccount = true } } label: {
                VStack(spacing: 2) {
                    Image(systemName: "plus").font(.app(.title3).weight(.semibold))
                    Text("Счёт").font(.app(.subheadline).weight(.semibold))
                }
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, minHeight: 66)
                .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Добавить счёт")
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
    }
}

/// Moves the dragged account to the place of the one it is held over.
private struct AccountDropDelegate: DropDelegate {
    let target: UUID
    let order: [UUID]
    @Binding var dragged: UUID?
    let save: ([UUID]) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragged, dragged != target,
              let from = order.firstIndex(of: dragged), let to = order.firstIndex(of: target) else { return }
        var next = order
        next.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        save(next)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragged = nil
        return true
    }
}

struct AccountTile: View {
    let account: Account
    let balance: Minor

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 26)
                Text(account.name).font(.adaptive(.app(size: 13), mac: .app(size: 15))).foregroundStyle(Palette.note).lineLimit(1)
                Spacer(minLength: 0)
                if account.excludedFromStats {
                    Image(systemName: "eye.slash").font(.app(.caption)).foregroundStyle(Palette.note)
                        .accessibilityLabel("Не в статистике")
                }
            }
            Text(Money.format(balance, account.currency))
                .font(.adaptive(.app(size: 16, weight: .bold), mac: .app(size: 20, weight: .bold)).monospacedDigit())
                .foregroundStyle(balance < 0 ? Palette.expense : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.cardBackground)
                .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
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
                        .font(.app(.subheadline).weight(.semibold))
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
        case .frequent: nil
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
        case .frequent: FrequentTiles()
        }
    }

    private var balanceTrend: some View {
        let points = book.balanceTrend(in: Period(mode: .month))
        let previous = book.totalBalance(at: month.range.start)
        let now = book.totalBalance()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Money.format(now, book.baseCurrency)).font(.app(.title2).weight(.bold).monospacedDigit())
                ChangeBadge(current: now, previous: previous)
            }
            Text("С начала месяца").font(.app(.caption)).foregroundStyle(Palette.note)
            if let forecast = book.forecast(to: month.range) {
                Text("К концу месяца останется ≈ \(Money.format(forecast.end, book.baseCurrency))")
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(forecast.end < 0 ? Palette.expense : Palette.chart)
                if forecast.daysLeft > 0, forecast.savings > 0 {
                    Text("Можно отложить на цели ≈ \(Money.format(forecast.savings, book.baseCurrency))")
                        .font(.app(.caption))
                        .foregroundStyle(Palette.note)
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
                Text("Разница").foregroundStyle(Palette.note)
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
                .font(.app(.caption).weight(.bold))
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
                Text(title).foregroundStyle(Palette.note)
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
                AxisValueLabel { if let number = value.as(Double.self) { Text(Money.compact(Minor(number * 100))).foregroundStyle(Palette.note) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU"))).foregroundStyle(Palette.note)
            }
        }
        .accessibilityLabel("График баланса")
    }
}

/// The ring itself, drawn by hand: a `Chart` is built only when it scrolls into view, and that held the scroll up.
struct ShareRing: View {
    let shares: [CategoryShare]
    /// The hole, as a part of the radius.
    var hole: CGFloat = 0.62
    var corner: CGFloat = 4

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = min(size.width, size.height) / 2, inner = outer * hole
            let parts = shares.filter { $0.amount > 0 }
            let total = parts.reduce(0) { $0 + Money.double($1.amount) }
            guard total > 0 else { return }
            var start = -CGFloat.pi / 2
            for part in parts {
                let angle = CGFloat(Money.double(part.amount) / total) * 2 * .pi
                defer { start += angle }
                let color = part.category.map { AppColors.color($0.color) } ?? .gray
                if parts.count == 1 {
                    let middle = (outer + inner) / 2
                    context.stroke(Path(ellipseIn: CGRect(x: center.x - middle, y: center.y - middle, width: middle * 2, height: middle * 2)),
                                   with: .color(color), lineWidth: outer - inner)
                    continue
                }
                // Half the slice's width at the hole: a thin slice gets a smaller gap and smaller corners.
                let half = inner * sin(min(angle / 2, .pi / 2))
                let gap = min(1.5, half / 2)
                let round = min(corner, (half - gap) * 0.9)
                // A slice smaller by `round` on every side, then outlined that wide: its corners come out round.
                let far = outer - round, near = inner + round, side = gap + round
                let farTurn = asin(min(1, side / far)), nearTurn = asin(min(1, side / near))
                var slice = Path()
                slice.addArc(center: center, radius: far, startAngle: .radians(start + farTurn), endAngle: .radians(start + angle - farTurn), clockwise: false)
                slice.addArc(center: center, radius: near, startAngle: .radians(start + angle - nearTurn), endAngle: .radians(start + nearTurn), clockwise: true)
                slice.closeSubpath()
                context.fill(slice, with: .color(color))
                context.stroke(slice, with: .color(color), style: StrokeStyle(lineWidth: round * 2, lineJoin: .round))
            }
        }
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
        ShareRing(shares: shares).overlay {
            VStack(spacing: 2) {
                Text("Всего").font(.app(.caption)).foregroundStyle(Palette.note)
                Text(Money.format(total, currency)).font(.app(.subheadline).weight(.bold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 30)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("По категориям, всего \(Money.format(total, currency))")
    }

    private func legend(_ shown: [CategoryShare], rest: Minor, total: Minor) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(shown) { share in
                HStack(spacing: 8) {
                    IconBadge(icon: share.category?.icon ?? "questionmark", tint: share.category.map { AppColors.color($0.color) } ?? .gray, size: 26)
                    Text(share.category?.name ?? "Без категории").lineLimit(1)
                    Spacer(minLength: 6)
                    Text(share.share > 0 && share.share < 0.01 ? "<1 %" : "\(Int((share.share * 100).rounded())) %").font(.app(.caption).weight(.semibold)).foregroundStyle(Palette.note)
                    Text(Money.format(share.amount, currency)).fontWeight(.semibold).monospacedDigit().lineLimit(1)
                }
                .font(.app(.subheadline))
            }
            if rest > 0 {
                HStack {
                    Text("Остальное").foregroundStyle(Palette.note)
                    Spacer()
                    Text(Money.format(rest, currency)).fontWeight(.semibold).monospacedDigit()
                }
                .font(.app(.subheadline))
            }
        }
    }
}

/// Which widgets the home screen shows, and in what order.
struct WidgetSettings: View {
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    /// Without the carousel: it has its own section, since it always stands at the top.
    @State private var widgets: [DashboardWidget] = []
    @State private var carousel = true
    @State private var charts: [HomeChart] = []
    @State private var paywall: PlusFeature?

    @ViewBuilder private var carouselSection: some View {
        ListSection {
            Toggle(isOn: $carousel.animation()) { Label("Показывать", systemImage: DashboardWidget.balanceTrend.icon) }
            if carousel {
                ForEach(charts) { chart in
                    chartRow(chart) {
                        // The last one goes together with the carousel and stays for the next time.
                        Button { withAnimation { if charts.count > 1 { charts.removeAll { $0 == chart } } else { carousel = false } } } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(Palette.expense)
                        }
                        .accessibilityLabel("Убрать \(chart.title)")
                    }
                }
                .onMove { charts.move(fromOffsets: $0, toOffset: $1) }
                ForEach(HomeChart.allCases.filter { !charts.contains($0) }) { chart in
                    chartRow(chart) {
                        Button { withAnimation { charts.append(chart) } } label: {
                            Image(systemName: "plus.circle.fill").foregroundStyle(Palette.income)
                        }
                        .accessibilityLabel("Добавить \(chart.title)")
                    }
                }
            }
        } header: {
            Text(DashboardWidget.balanceTrend.title)
        } footer: {
            if carousel { Text("Графики вверху главной, листаются вбок. Чтобы поменять порядок, удержите строку и перетащите.") }
        }
        .cardRows()
    }

    private func chartRow(_ chart: HomeChart, @ViewBuilder button: () -> some View) -> some View {
        let locked = !Entitlements.shared.allows(chart: chart)
        return HStack {
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text(chart.title)
                    Text(chart.purpose).font(.app(.caption)).foregroundStyle(Palette.note)
                }
            } icon: { Image(systemName: chart.icon) }
            Spacer()
            if locked {
                Button { paywall = .overview } label: { Image(systemName: "lock.fill").foregroundStyle(Palette.note) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(chart.title), по подписке")
            } else {
                button().buttonStyle(.plain)
            }
        }
    }

    var body: some View {
        FormChrome {
            List {
                carouselSection
                ListSection("На главной") {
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
                let hidden = DashboardWidget.allCases.filter { !widgets.contains($0) && $0 != .balanceTrend }
                if !hidden.isEmpty {
                    ListSection("Можно добавить") {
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
                Button("Готово") {
                    AppSettings.shared.homeCharts = charts
                    store.setWidgets((carousel ? [.balanceTrend] : []) + widgets)
                    close()
                }
            }
            .paywall($paywall)
            .onAppear {
                let saved = DashboardWidget.home(store.book.widgets, frequentAt: AppSettings.shared.frequentPlace)
                carousel = saved.contains(.balanceTrend)
                widgets = saved.filter { $0 != .balanceTrend }
                charts = AppSettings.shared.homeCharts
            }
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
                    .font(.app(size: 20, weight: .semibold))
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
