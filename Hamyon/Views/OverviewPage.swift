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
        if showsCards {
            VStack(alignment: .leading, spacing: 16) {
                yearBar
                ForEach(months) { month in
                    MonthCard(month: month)
                        .id(month.start)
                }
                TotalsCard(months: months)
                footnote
            }
            .onAppear { scrollToCurrentMonth(proxy) }
            .onChange(of: year) { scrollToCurrentMonth(proxy) }
        } else {
            // The year and the column titles stay at the top while the months scroll under them.
            let table = OverviewTable(months: months)
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    table.rows
                    footnote.padding(.top, 16)
                } header: {
                    // One rounded block: the year and the column titles, with the corners of the table below it.
                    VStack(spacing: 0) {
                        yearBar.padding(.horizontal, 12).padding(.vertical, 12)
                        table.header
                    }
                    .background {
                        Rectangle().fill(.regularMaterial)
                        Rectangle().fill(Color.cardBackground)
                    }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous))
                    .padding(.top, 4)
                }
            }
        }
        }
    }

    private var footnote: some View {
        Text("Свободные деньги: доходы минус долги, кредиты и бюджет. Пока в месяце нет дохода, они не считаются. Кредиты включают платежи по графику вперёд.")
            .font(.footnote).foregroundStyle(.secondary)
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
    let month = date.formatted(.dateTime.month(.wide).locale(Locale(identifier: "ru_RU")))
    let year = AppCalendar.current.component(.year, from: date) % 100
    return month.prefix(1).uppercased() + month.dropFirst() + String(format: " %02d г.", year)
}

private struct MonthCard: View {
    let month: OverviewMonth

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(monthTitle(month.start)).font(.title3.weight(.semibold))
            Divider()
            AmountLine(title: "Доходы", amount: amount(month.income), tint: Palette.income)
            AmountLine(title: "Долги", amount: amount(month.debts), tint: Palette.loan)
            AmountLine(title: "Кредиты", amount: amount(month.loans), tint: Palette.loan)
            AmountLine(title: "Бюджет", amount: amount(month.budget), tint: Palette.expense)
            AmountLine(title: "Свободные деньги", amount: amount(month.free ?? 0), tint: (month.free ?? 0) < 0 ? Palette.expense : Palette.balance)
        }
        .card()
        .overlay {
            if (month.free ?? 0) < 0 {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.expense.opacity(0.5), lineWidth: 1.5)
            }
        }
    }
}

private struct TotalsCard: View {
    let months: [OverviewMonth]

    var body: some View {
        let free = months.reduce(Minor(0)) { $0 + ($1.free ?? 0) }
        VStack(alignment: .leading, spacing: 10) {
            Text("Итого").font(.title3.weight(.semibold))
            Divider()
            AmountLine(title: "Доходы", amount: amount(months.reduce(0) { $0 + $1.income }), tint: Palette.income)
            AmountLine(title: "Долги", amount: amount(months.reduce(0) { $0 + $1.debts }), tint: Palette.loan)
            AmountLine(title: "Кредиты", amount: amount(months.reduce(0) { $0 + $1.loans }), tint: Palette.loan)
            AmountLine(title: "Бюджет", amount: amount(months.reduce(0) { $0 + $1.budget }), tint: Palette.expense)
            HStack {
                Text("Свободные деньги").font(.body.weight(.bold))
                Spacer()
                BalancePill(amount: amount(free))
            }
        }
        .card()
    }
}

private struct OverviewTable {
    let months: [OverviewMonth]

    #if os(macOS)
    private let monthWidth: CGFloat = 190
    private let rowPadding: CGFloat = 17
    #else
    private let monthWidth: CGFloat = 120
    private let rowPadding: CGFloat = 12
    #endif

    var header: some View {
        row([head("Месяц", leading: true)] + ["Доходы", "Долги", "Кредиты", "Бюджет", "Свободные деньги"].map { head($0) })
            .background(Palette.accent.opacity(0.12))
    }

    var rows: some View {
        VStack(spacing: 0) {
            ForEach(months) { month in
                row([
                    AnyView(Text(monthTitle(month.start)).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)),
                    AnyView(AmountText(amount: amount(month.income), tint: Palette.income)),
                    AnyView(AmountText(amount: amount(month.debts), tint: Palette.loan)),
                    AnyView(AmountText(amount: amount(month.loans), tint: Palette.loan)),
                    AnyView(AmountText(amount: amount(month.budget), tint: Palette.expense)),
                    AnyView(AmountText(amount: amount(month.free ?? 0), tint: (month.free ?? 0) < 0 ? Palette.expense : Palette.balance)),
                ])
                .background((month.free ?? 0) < 0 ? Palette.expense.opacity(0.07) : .clear)
            }
            Divider()
            row([
                AnyView(Text("Итого").frame(maxWidth: .infinity, alignment: .leading)),
                AnyView(AmountText(amount: amount(months.reduce(0) { $0 + $1.income }), tint: Palette.income)),
                AnyView(AmountText(amount: amount(months.reduce(0) { $0 + $1.debts }), tint: Palette.loan)),
                AnyView(AmountText(amount: amount(months.reduce(0) { $0 + $1.loans }), tint: Palette.loan)),
                AnyView(AmountText(amount: amount(months.reduce(0) { $0 + $1.budget }), tint: Palette.expense)),
                AnyView(AmountText(amount: amount(months.reduce(0) { $0 + ($1.free ?? 0) }))),
            ])
            .fontWeight(.semibold)
            .background(Palette.accent.opacity(0.14))
        }
        .background(Color.cardBackground)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20))
    }

    private func row(_ cells: [some View]) -> some View {
        HStack(spacing: 0) {
            cells[0].frame(width: monthWidth, alignment: .leading)
            ForEach(1..<cells.count, id: \.self) { index in
                cells[index].frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        #if os(macOS)
        .font(.system(size: 17))
        #endif
        .padding(.horizontal, 14)
        .padding(.vertical, rowPadding)
    }

    private func head(_ title: String, leading: Bool = false) -> AnyView {
        AnyView(Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .multilineTextAlignment(leading ? .leading : .trailing)
            .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing))
    }
}

#if os(iOS)
import UIKit

/// Turns the whole screen to landscape and back by hand, so the overview can show its table without turning the phone.
enum ScreenTurn {
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private static var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    static func turn() {
        guard let scene else { return }
        request(scene.interfaceOrientation.isLandscape ? .portrait : .landscapeRight)
    }

    static func portrait() {
        guard let scene, scene.interfaceOrientation.isLandscape else { return }
        request(.portrait)
    }

    private static func request(_ mask: UIInterfaceOrientationMask) {
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }
}
#endif
