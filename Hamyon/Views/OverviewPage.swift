import SwiftUI

/// The year at a glance: a card per month on a held-upright iPhone, a table everywhere else
/// (the Mac, the iPad, an iPhone turned sideways).
struct YearOverview: View {
    let accountIDs: Set<UUID>?
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var year = AppCalendar.current.component(.year, from: .now)

    private var showsCards: Bool { sizeClass == .compact && verticalSizeClass != .compact }

    var body: some View {
        let months = store.book.overview(year: year, accounts: accountIDs)
        ScrollViewReader { proxy in
        VStack(alignment: .leading, spacing: 16) {
            yearBar
            if showsCards {
                ForEach(months) { month in
                    MonthCard(month: month)
                        .id(month.start)
                }
                TotalsCard(months: months)
            } else {
                OverviewTable(months: months)
            }
            Text("Остаток месяца: доходы минус долги и расходы.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .onAppear { scrollToCurrentMonth(proxy) }
        .onChange(of: year) { scrollToCurrentMonth(proxy) }
        }
    }

    /// The cards run from January; bring the current month into view.
    private func scrollToCurrentMonth(_ proxy: ScrollViewProxy) {
        guard showsCards, year == AppCalendar.current.component(.year, from: .now),
              let start = AppCalendar.current.dateInterval(of: .month, for: .now)?.start else { return }
        DispatchQueue.main.async { proxy.scrollTo(start, anchor: .top) }
    }

    private var yearBar: some View {
        HStack {
            CircleIconButton(icon: "chevron.left", label: "Предыдущий год") { year -= 1 }
            Spacer()
            Text(String(year)).font(.headline).monospacedDigit()
            Spacer()
            CircleIconButton(icon: "chevron.right", label: "Следующий год") { year += 1 }
        }
    }
}

private func amount(_ value: Minor) -> Double { Money.double(value) }

private func monthTitle(_ date: Date) -> String {
    let title = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "ru_RU")))
    return title.prefix(1).uppercased() + title.dropFirst()
}

private struct MonthCard: View {
    let month: OverviewMonth

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(monthTitle(month.start)).font(.title3.weight(.semibold))
                Spacer()
                BalancePill(amount: amount(month.rest))
            }
            Divider()
            AmountLine(title: "Доходы", amount: amount(month.income), tint: Palette.income)
            AmountLine(title: "Долги", amount: amount(month.debts), tint: Palette.loan)
            AmountLine(title: "Расходы", amount: amount(month.expenses), tint: Palette.expense)
            AmountLine(title: "Остаток", amount: amount(month.rest), tint: month.rest < 0 ? Palette.expense : Palette.balance)
        }
        .card()
        .overlay {
            if month.rest < 0 {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.expense.opacity(0.5), lineWidth: 1.5)
            }
        }
    }
}

private struct TotalsCard: View {
    let months: [OverviewMonth]

    var body: some View {
        let rest = months.reduce(Minor(0)) { $0 + $1.rest }
        VStack(alignment: .leading, spacing: 10) {
            Text("Итого за год").font(.title3.weight(.semibold))
            Divider()
            AmountLine(title: "Доходы", amount: amount(months.reduce(0) { $0 + $1.income }), tint: Palette.income)
            AmountLine(title: "Долги", amount: amount(months.reduce(0) { $0 + $1.debts }), tint: Palette.loan)
            AmountLine(title: "Расходы", amount: amount(months.reduce(0) { $0 + $1.expenses }), tint: Palette.expense)
            HStack {
                Text("Остаток").font(.body.weight(.bold))
                Spacer()
                BalancePill(amount: amount(rest))
            }
        }
        .card()
    }
}

private struct OverviewTable: View {
    let months: [OverviewMonth]

    #if os(macOS)
    private let monthWidth: CGFloat = 190
    #else
    private let monthWidth: CGFloat = 150
    #endif

    var body: some View {
        VStack(spacing: 0) {
            row(head("Месяц", leading: true), head("Доходы"), head("Долги"), head("Расходы"), head("Остаток"))
                .background(Palette.accent.opacity(0.12))
            Divider()
            ForEach(months) { month in
                row(
                    Text(monthTitle(month.start)).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading),
                    AmountText(amount: amount(month.income), tint: Palette.income),
                    AmountText(amount: amount(month.debts), tint: Palette.loan),
                    AmountText(amount: amount(month.expenses), tint: Palette.expense),
                    AmountText(amount: amount(month.rest), tint: month.rest < 0 ? Palette.expense : Palette.balance)
                )
                .background(month.rest < 0 ? Palette.expense.opacity(0.07) : .clear)
            }
            Divider()
            row(
                Text("Итого").frame(maxWidth: .infinity, alignment: .leading),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.income }), tint: Palette.income),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.debts }), tint: Palette.loan),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.expenses }), tint: Palette.expense),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.rest }))
            )
            .fontWeight(.semibold)
            .background(Palette.accent.opacity(0.14))
        }
        .background(Color.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.quaternary) }
    }

    private func row<A: View, B: View, C: View, D: View, E: View>(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E) -> some View {
        HStack(spacing: 0) {
            a.frame(width: monthWidth, alignment: .leading)
            ForEach(0..<4, id: \.self) { index in
                Group {
                    switch index {
                    case 0: b
                    case 1: c
                    case 2: d
                    default: e
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        #if os(macOS)
        .font(.system(size: 17))
        #endif
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func head(_ title: String, leading: Bool = false) -> some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .multilineTextAlignment(leading ? .leading : .trailing)
            .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }
}
