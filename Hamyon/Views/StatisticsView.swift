import SwiftUI
import Charts

enum StatisticsPage: String, CaseIterable, Identifiable {
    case balance, spending, flow, report

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balance: "Баланс"
        case .spending: "Расходы"
        case .flow: "Поток"
        case .report: "Отчёт"
        }
    }
}

/// Balance trend, spending structure, cash flow and a report table, for a period and a set of accounts.
struct StatisticsView: View {
    @Environment(Store.self) private var store
    @State private var page = StatisticsPage.spending
    @State private var period = Period(mode: .month)
    /// Empty means the usual set: every account that counts in statistics.
    @State private var accountIDs: Set<UUID> = []
    @State private var showIncome = false
    @State private var openedCategory: CategoryShare?

    private var book: Book { store.book }
    private var ids: Set<UUID>? { accountIDs.isEmpty ? nil : accountIDs }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Раздел", selection: $page) {
                    ForEach(StatisticsPage.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                PeriodBar(period: $period)
                switch page {
                case .balance: balancePage
                case .spending: spendingPage
                case .flow: flowPage
                case .report: reportPage
                }
            }
            .padding(16)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Статистика")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .automatic) { accountMenu }
        }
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
        let end = book.totalBalance(at: min(period.range.end, .now), accounts: ids)
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    HeroAmount(caption: "Баланс на конец периода", amount: end, currency: book.baseCurrency)
                    ChangeBadge(current: end, previous: start)
                }
                if points.count > 1 {
                    BalanceChart(points: points).frame(height: 240)
                } else {
                    EmptyHint(title: "Мало данных", message: "График появится, когда наберётся несколько дней записей.", icon: "chart.line.uptrend.xyaxis")
                }
            }
            .card()
            if let forecast = book.forecast(to: period.range, accounts: ids) {
                ForecastCard(forecast: forecast, currency: book.baseCurrency)
            }
            VStack(spacing: 10) {
                AmountLine(title: "В начале периода", amount: Money.double(start))
                AmountLine(title: "Изменение", amount: Money.double(end - start), tint: end >= start ? Palette.income : Palette.expense)
            }
            .card()
        }
    }

    private var spendingPage: some View {
        let type: RecordType = showIncome ? .income : .expense
        let shares = book.structure(type, in: period.range, accounts: ids)
        let total = book.total(type, in: period.range, accounts: ids)
        let previous = book.total(type, in: period.previous.range, accounts: ids)
        return VStack(alignment: .leading, spacing: 16) {
            Picker("Что показать", selection: $showIncome) {
                Text("Расходы").tag(false)
                Text("Доходы").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    HeroAmount(caption: showIncome ? "Пришло за период" : "Потрачено за период", amount: total, currency: book.baseCurrency)
                    if period.mode != .all { ChangeBadge(current: total, previous: previous, growthIsGood: showIncome) }
                }
                if shares.isEmpty {
                    EmptyHint(title: showIncome ? "Доходов нет" : "Трат нет", message: "За выбранный период записей нет.", icon: "chart.pie")
                } else {
                    SpendingDonut(shares: shares, currency: book.baseCurrency, limit: 0)
                        .frame(maxWidth: .infinity)
                }
            }
            .card()
            if !shares.isEmpty {
                VStack(spacing: 0) {
                    ForEach(shares) { share in
                        Button { openedCategory = share } label: {
                            HStack(spacing: 12) {
                                IconBadge(icon: share.category?.icon ?? "questionmark", tint: share.category.map { AppColors.color($0.color) } ?? .gray)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(share.category?.name ?? "Без категории").lineLimit(1)
                                        Spacer()
                                        Text(Money.format(share.amount, book.baseCurrency)).fontWeight(.semibold).monospacedDigit()
                                    }
                                    ProgressBar(value: share.share, warnAt: 2, tint: share.category.map { AppColors.color($0.color) } ?? .gray)
                                }
                                Text("\(Int((share.share * 100).rounded())) %")
                                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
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

    private var flowPage: some View {
        let points = book.cashFlow(in: period, accounts: ids)
        let income = book.total(.income, in: period.range, accounts: ids)
        let expense = book.total(.expense, in: period.range, accounts: ids)
        let previousNet = book.total(.income, in: period.previous.range, accounts: ids) - book.total(.expense, in: period.previous.range, accounts: ids)
        let monthly = period.mode == .year || period.mode == .all
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    HeroAmount(caption: "Приход минус уход", amount: income - expense, currency: book.baseCurrency)
                    if period.mode != .all { ChangeBadge(current: income - expense, previous: previousNet) }
                }
                if points.allSatisfy({ $0.income == 0 && $0.expense == 0 }) {
                    EmptyHint(title: "Нет движения", message: "За период не было доходов и расходов.", icon: "chart.bar")
                } else {
                    Chart {
                        ForEach(points) { point in
                            BarMark(x: .value("Дата", point.start, unit: monthly ? .month : .day),
                                    y: .value("Сумма", Money.double(point.income)))
                                .foregroundStyle(by: .value("Тип", "Доходы"))
                                .position(by: .value("Тип", "Доходы"))
                            BarMark(x: .value("Дата", point.start, unit: monthly ? .month : .day),
                                    y: .value("Сумма", Money.double(point.expense)))
                                .foregroundStyle(by: .value("Тип", "Расходы"))
                                .position(by: .value("Тип", "Расходы"))
                        }
                    }
                    .chartForegroundStyleScale(["Доходы": Palette.income, "Расходы": Palette.expense])
                    .chartYAxis {
                        AxisMarks { value in
                            AxisGridLine()
                            AxisValueLabel { if let number = value.as(Double.self) { Text(Money.compact(Minor(number * 100))) } }
                        }
                    }
                    .frame(height: 240)
                }
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                FlowLine(title: "Доходы", amount: income, total: max(income, expense), tint: Palette.income, currency: book.baseCurrency)
                FlowLine(title: "Расходы", amount: expense, total: max(income, expense), tint: Palette.expense, currency: book.baseCurrency)
            }
            .card()
        }
    }

    private var reportPage: some View {
        let current = period.range
        let previous = period.previous.range
        let incomeRows = reportRows(.income, current: current, previous: previous)
        let expenseRows = reportRows(.expense, current: current, previous: previous)
        return VStack(alignment: .leading, spacing: 16) {
            reportTable(title: "Доходы", rows: incomeRows, type: .income)
            reportTable(title: "Расходы", rows: expenseRows, type: .expense)
            if period.mode != .all {
                Text("Проценты сравнивают с таким же периодом раньше: (сейчас − тогда) ÷ тогда.")
                    .font(.footnote).foregroundStyle(.secondary)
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
                Text("Нет записей").foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                HStack(spacing: 10) {
                    IconBadge(icon: row.category?.icon ?? "questionmark", tint: row.category.map { AppColors.color($0.color) } ?? .gray, size: 28)
                    Text(row.category?.name ?? "Без категории").lineLimit(1)
                    Spacer()
                    if period.mode != .all { ChangeBadge(current: row.current, previous: row.previous, growthIsGood: type == .income) }
                    Text(Money.format(row.current, book.baseCurrency)).monospacedDigit().frame(minWidth: 90, alignment: .trailing)
                }
                .font(.subheadline)
            }
        }
        .card()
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
                Section(day.day.dayTitle) {
                    ForEach(day.records) { record in
                        Button { router.edit(record) } label: { RecordRow(record: record, book: book) }
                            .buttonStyle(.plain)
                    }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(book.category(categoryID)?.name ?? "Без категории")
        .inlineTitle()
    }
}

/// Where the balance is heading by the end of the period, and from what.
struct ForecastCard: View {
    let forecast: BalanceForecast
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                HeroAmount(caption: "Прогноз на конец периода", amount: forecast.end, currency: currency)
                ChangeBadge(current: forecast.end, previous: forecast.now)
            }
            VStack(spacing: 8) {
                line("Сейчас", forecast.now, tint: .primary)
                line("Плановые платежи", forecast.planned, tint: forecast.planned < 0 ? Palette.expense : Palette.income, signed: true)
                line("Обычные доходы и траты", forecast.usual, tint: forecast.usual < 0 ? Palette.expense : Palette.income, signed: true)
            }
            Text("Осталось дней: \(forecast.daysLeft). Обычные — средний приход и уход за последние 90 дней без плановых платежей и долгов.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func line(_ title: String, _ amount: Minor, tint: Color, signed: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(Money.format(amount, currency, sign: signed)).fontWeight(.semibold).monospacedDigit().foregroundStyle(tint)
        }
    }
}
