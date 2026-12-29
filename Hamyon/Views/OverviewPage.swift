import SwiftUI

/// The year at a glance: a card per month on a held-upright iPhone, a table everywhere else
/// (the Mac, the iPad, an iPhone turned sideways).
struct YearOverview: View {
    let accountIDs: Set<UUID>?
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// The year the list starts with.
    @State private var year = AppCalendar.current.component(.year, from: .now)
    /// How many following years "Показать ещё" has added.
    @State private var more = 0
    /// The current month has been brought into view.
    @State private var placed = false

    private var showsCards: Bool { sizeClass == .compact && verticalSizeClass != .compact }

    var body: some View {
        let book = store.book
        let months = (0...more).flatMap { book.overview(year: year + $0, accounts: accountIDs, extend: false) }
        // The button is there while the next year has something to show.
        let hasMore = book.hasOverviewData(year: year + more + 1, accounts: accountIDs)
        ScrollViewReader { proxy in
        if showsCards {
            VStack(alignment: .leading, spacing: 16) {
                yearBar
                ForEach(months) { month in
                    MonthCard(month: month)
                        .id(month.start)
                }
                TotalsCard(months: months)
                if hasMore || more > 0 { moreButtons(hasMore: hasMore) }
                footnote
            }
            // Once the cards are laid out: earlier the scroll view still has the height of the page before.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                guard !placed, height > 0 else { return }
                placed = true
                scrollToCurrentMonth(proxy)
            }
            .onChange(of: year) { scrollToCurrentMonth(proxy) }
        } else {
            // The year and the column titles stay at the top while the months scroll under them.
            let table = OverviewTable(months: months)
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                ListSection {
                    table.rows
                    if hasMore || more > 0 { moreButtons(hasMore: hasMore).padding(.top, 16) }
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
            .font(.app(.footnote)).foregroundStyle(Palette.note)
    }

    /// The cards run from January; bring the current month into view.
    private func scrollToCurrentMonth(_ proxy: ScrollViewProxy) {
        guard showsCards, year == AppCalendar.current.component(.year, from: .now),
              let start = AppCalendar.current.dateInterval(of: .month, for: .now)?.start else { return }
        DispatchQueue.main.async { proxy.scrollTo(start, anchor: .top) }
    }

    /// "Скрыть" takes the last added year off again, "Показать ещё" adds the next one.
    private func moreButtons(hasMore: Bool) -> some View {
        HStack(spacing: 12) {
            if more > 0 {
                Button { withAnimation { more -= 1 } } label: {
                    Label("Скрыть", systemImage: "chevron.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityHint("Убирает последний добавленный год")
            }
            if hasMore {
                Button { withAnimation { more += 1 } } label: {
                    Label("Показать ещё", systemImage: "chevron.down").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityHint("Добавляет следующий год в конец списка")
            }
        }
    }

    private var yearBar: some View {
        HStack {
            CircleIconButton(icon: "chevron.left", label: tr("Предыдущий год")) { year -= 1; more = 0 }
            Spacer()
            Text(String(year)).font(.app(.headline)).monospacedDigit()
            Spacer()
            CircleIconButton(icon: "chevron.right", label: tr("Следующий год")) { year += 1; more = 0 }
        }
    }
}

private func amount(_ value: Minor) -> Double { Money.double(value) }

private func monthTitle(_ date: Date) -> String {
    let month = date.formatted(.dateTime.month(.wide).locale(Language.shared.locale))
    let year = AppCalendar.current.component(.year, from: date) % 100
    return month.prefix(1).uppercased() + month.dropFirst() + " " + tr("\(String(format: "%02d", year)) г.")
}

private struct MonthCard: View {
    let month: OverviewMonth

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(monthTitle(month.start)).font(.app(.title3).weight(.semibold))
            Divider()
            AmountLine(title: tr("Доходы"), amount: amount(month.income), tint: Palette.income)
            AmountLine(title: tr("Долги"), amount: amount(month.debts), tint: Palette.loan)
            AmountLine(title: tr("Кредиты"), amount: amount(month.loans), tint: Palette.loan)
            AmountLine(title: tr("Бюджет"), amount: amount(month.budget), tint: Palette.expense)
            AmountLine(title: tr("Свободные деньги"), amount: amount(month.free ?? 0), tint: (month.free ?? 0) < 0 ? Palette.expense : Palette.balance)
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
            Text("Итого").font(.app(.title3).weight(.semibold))
            Divider()
            AmountLine(title: tr("Доходы"), amount: amount(months.reduce(0) { $0 + $1.income }), tint: Palette.income)
            AmountLine(title: tr("Долги"), amount: amount(months.reduce(0) { $0 + $1.debts }), tint: Palette.loan)
            AmountLine(title: tr("Кредиты"), amount: amount(months.reduce(0) { $0 + $1.loans }), tint: Palette.loan)
            AmountLine(title: tr("Бюджет"), amount: amount(months.reduce(0) { $0 + $1.budget }), tint: Palette.expense)
            HStack {
                Text("Свободные деньги").font(.app(.body).weight(.bold))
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
        row([head(tr("Месяц"), leading: true)] + [tr("Доходы"), tr("Долги"), tr("Кредиты"), tr("Бюджет"), tr("Свободные деньги")].map { head($0) })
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
        .font(.app(size: 17))
        #endif
        .padding(.horizontal, 14)
        .padding(.vertical, rowPadding)
    }

    private func head(_ title: String, leading: Bool = false) -> AnyView {
        AnyView(Text(title)
            .font(.app(.subheadline).weight(.bold))
            .foregroundStyle(Palette.note)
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
        request(scene.effectiveGeometry.interfaceOrientation.isLandscape ? .portrait : .landscapeRight)
    }

    static func portrait() {
        guard let scene, scene.effectiveGeometry.interfaceOrientation.isLandscape else { return }
        request(.portrait)
    }

    private static func request(_ mask: UIInterfaceOrientationMask) {
        scene?.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }
}
#endif
