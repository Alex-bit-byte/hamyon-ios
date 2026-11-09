import SwiftUI

/// The year at a glance: a card per month on a held-upright iPhone, a table everywhere else
/// (the Mac, the iPad, an iPhone turned sideways). Savings are typed in by hand for each month.
struct YearOverview: View {
    let accountIDs: Set<UUID>?
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var year = AppCalendar.current.component(.year, from: .now)
    @State private var editing: SavingsTarget?

    private var showsCards: Bool { sizeClass == .compact && verticalSizeClass != .compact }

    var body: some View {
        let months = store.book.overview(year: year, accounts: accountIDs)
        ScrollViewReader { proxy in
        VStack(alignment: .leading, spacing: 16) {
            yearBar
            if showsCards {
                ForEach(months) { month in
                    MonthCard(month: month) { editing = SavingsTarget(id: month.start) }
                        .id(month.start)
                }
                TotalsCard(months: months)
            } else {
                OverviewTable(months: months) { editing = SavingsTarget(id: $0) }
            }
            Text("Остаток: доходы минус долги, расходы и накопления месяца. Накопления вводятся вручную.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .entryPanel(item: $editing, height: 460) { target in
            SavingsForm(month: target.id).appAppearance()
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

struct SavingsTarget: Identifiable { let id: Date }

private func amount(_ value: Minor) -> Double { Money.double(value) }

private func monthTitle(_ date: Date) -> String {
    let title = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "ru_RU")))
    return title.prefix(1).uppercased() + title.dropFirst()
}

private struct MonthCard: View {
    let month: OverviewMonth
    let editSavings: () -> Void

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
            Button(action: editSavings) {
                HStack(spacing: 10) {
                    Image(systemName: "banknote.fill")
                    Text("Накопления").fontWeight(.semibold)
                    Spacer()
                    AmountText(amount: amount(month.savings), tint: Palette.savingsButton).fontWeight(.bold)
                    Image(systemName: "pencil.circle.fill").font(.title3)
                }
                .foregroundStyle(Palette.savingsButton)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Palette.savingsButton.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.savingsButton.opacity(0.4), lineWidth: 1) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Изменить сумму накоплений")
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
            AmountLine(title: "Накопления", amount: amount(months.reduce(0) { $0 + $1.savings }), tint: Palette.saving)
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
    let editSavings: (Date) -> Void

    #if os(macOS)
    private let monthWidth: CGFloat = 190
    #else
    private let monthWidth: CGFloat = 150
    #endif

    var body: some View {
        VStack(spacing: 0) {
            row(head("Месяц", leading: true), head("Доходы"), head("Долги"), head("Расходы"), head("Остаток"), head("Накопления"))
                .background(Palette.accent.opacity(0.12))
            Divider()
            ForEach(months) { month in
                row(
                    Text(monthTitle(month.start)).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading),
                    AmountText(amount: amount(month.income), tint: Palette.income),
                    AmountText(amount: amount(month.debts), tint: Palette.loan),
                    AmountText(amount: amount(month.expenses), tint: Palette.expense),
                    AmountText(amount: amount(month.rest), tint: month.rest < 0 ? Palette.expense : Palette.balance),
                    savingsButton(month)
                )
                .background(month.rest < 0 ? Palette.expense.opacity(0.07) : .clear)
            }
            Divider()
            row(
                Text("Итого").frame(maxWidth: .infinity, alignment: .leading),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.income }), tint: Palette.income),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.debts }), tint: Palette.loan),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.expenses }), tint: Palette.expense),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.rest })),
                AmountText(amount: amount(months.reduce(0) { $0 + $1.savings }), tint: Palette.saving)
            )
            .fontWeight(.semibold)
            .background(Palette.accent.opacity(0.14))
        }
        .background(Color.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.quaternary) }
    }

    private func row<A: View, B: View, C: View, D: View, E: View, F: View>(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F) -> some View {
        HStack(spacing: 0) {
            a.frame(width: monthWidth, alignment: .leading)
            ForEach(0..<5, id: \.self) { index in
                Group {
                    switch index {
                    case 0: b
                    case 1: c
                    case 2: d
                    case 3: e
                    default: f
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

    private func savingsButton(_ month: OverviewMonth) -> some View {
        Button { editSavings(month.start) } label: {
            AmountText(amount: amount(month.savings), tint: Palette.savingsButton)
                .fontWeight(.bold)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(minWidth: 64)
                .background(Palette.savingsButton.opacity(0.2), in: Capsule())
                .overlay { Capsule().strokeBorder(Palette.savingsButton.opacity(0.6), lineWidth: 1.5) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Накопления, \(monthTitle(month.start))")
        .accessibilityHint("Изменить сумму")
    }
}

/// Types in the savings of one month.
struct SavingsForm: View {
    let month: Date
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var text = ""
    @State private var keypadShown = true

    var body: some View {
        FormChrome {
            Form {
                Section {
                    AmountInput(title: "Накопления за \(monthTitle(month).lowercased())", text: $text, tint: Palette.savingsButton,
                                currency: store.book.baseCurrency, keypadShown: $keypadShown)
                } footer: {
                    Text("Сколько вы отложили в этом месяце. Пустое поле убирает накопления.")
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome("Накопления") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") {
                    store.setSavings(Money.parse(text) ?? 0, inMonthOf: month)
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $text, shown: $keypadShown)
            .onAppear {
                let saved = store.book.savings(inMonthOf: month)
                text = saved > 0 ? Money.editable(saved) : ""
            }
        }
    }
}
