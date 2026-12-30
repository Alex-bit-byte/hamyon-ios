import SwiftUI

/// A new account is made in steps: the kind, the name and currency, what is on it and where it came from. Fixing one stays `AccountForm`.
struct AccountScreen: View {
    let account: Account?
    /// Called with the id of an account that was just made, so a step screen can pick it.
    var onCreated: ((UUID) -> Void)?

    var body: some View {
        if let account { AccountForm(account: account) } else { AccountWizard(onCreated: onCreated) }
    }
}

private extension AccountKind {
    /// What is on such an account is usually owed.
    var isDebt: Bool { self == .credit || self == .loan }

    var nameIdeas: [String] {
        switch self {
        case .cash: [tr("Наличные"), tr("Кошелёк")]
        case .current: [tr("Текущий счёт"), tr("Зарплатный счёт")]
        case .card: [tr("Карта"), tr("Зарплатная карта")]
        case .savings: [tr("Копилка"), tr("Сбережения"), tr("Депозит")]
        case .credit: [tr("Кредитная карта")]
        case .loan: [tr("Кредит"), tr("Рассрочка")]
        case .investment: [tr("Инвестиции"), tr("Брокерский счёт")]
        case .other: [tr("Другой счёт")]
        }
    }
}

private enum MoneySource: CaseIterable, Identifiable {
    case existing, income, transfer

    var id: Self { self }

    var title: String {
        switch self {
        case .existing: tr("Уже были")
        case .income: tr("Новый доход")
        case .transfer: tr("Перевод с другого счёта")
        }
    }

    var hint: String {
        switch self {
        case .existing: tr("Войдут в остаток счёта, но не в доходы.")
        case .income: tr("Запишутся доходом сегодняшним числом.")
        case .transfer: tr("Спишутся с другого счёта, общая сумма денег не изменится.")
        }
    }

    var icon: String {
        switch self {
        case .existing: "clock.arrow.circlepath"
        case .income: "plus.circle.fill"
        case .transfer: "arrow.left.arrow.right"
        }
    }
}

private struct SourceRow: View {
    let source: MoneySource
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconBadge(icon: source.icon, tint: Palette.accent, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.title).font(.app(size: 15, weight: .semibold))
                    Text(source.hint).font(.app(size: 13)).foregroundStyle(Palette.note)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(on ? Palette.accent.opacity(0.16) : Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? Palette.accent : .clear, lineWidth: 2) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct AccountWizard: View {
    var onCreated: ((UUID) -> Void)?

    @Environment(Store.self) private var store
    @State private var draft = Account(name: "", currency: "TJS")
    @State private var balanceText = ""
    @State private var negative = false
    @State private var addingCurrency: CurrencyEditorRequest?
    @State private var started = false
    @State private var source = MoneySource.existing
    @State private var incomeCategoryID: UUID?
    @State private var fromID: UUID?

    private var book: Book { store.book }

    /// Money on a new account may have come today or from another account. Not asked while the book has no records:
    /// then everything on the accounts was there before.
    private var asksSource: Bool { balance > 0 && !book.records.isEmpty }

    private var balance: Minor {
        let amount = Money.parse(balanceText) ?? 0
        return negative ? -amount : amount
    }

    var body: some View {
        let icons = [(draft.kind.icon, draft.color)]
        WizardScreen(firstTitle: tr("Новый счёт"), title: tr("Счёт"), count: asksSource ? 4 : 3, saveTitle: tr("Создать счёт"),
                     dirty: !draft.name.isEmpty || !balanceText.isEmpty,
                     problemTitle: tr("Проверьте счёт"),
                     problem: { step in
                         if step == 1, draft.name.trimmingCharacters(in: .whitespaces).isEmpty { return tr("Введите название счёта.") }
                         if step == 2, !balanceText.isEmpty, Money.parse(balanceText) == nil { return tr("Баланс введён неверно.") }
                         if step == 3, source == .transfer, fromID == nil { return tr("Выберите счёт, с которого перевели деньги.") }
                         return nil
                     },
                     onSave: save) { step in
            switch step {
            case 0:
                WizardPage {
                    WizardQuestion(tr("Что это за счёт?"))
                    kindTiles
                }
            case 1:
                WizardPageWithSummary {
                    WizardSummary(text: draft.kind.title, icons: icons)
                } content: {
                    WizardQuestion(tr("Как назвать?"))
                    TextField("Название", text: $draft.name, prompt: Text("Например, «\(draft.kind.nameIdeas[0])»")).accessibilityLabel("Название").card(padding: 14)
                    let ideas = draft.kind.nameIdeas
                    WizardChips(titles: ideas, selected: ideas.firstIndex(of: draft.name) ?? -1) { draft.name = ideas[$0] }
                    WizardCaption(tr("Валюта"))
                    currencyChips
                    WizardCaption(tr("Цвет"))
                    ColorChoice(selection: $draft.color).card(padding: 14)
                    Toggle("Не учитывать в статистике", isOn: $draft.excludedFromStats).card(padding: 14)
                }
            case 3:
                WizardPageWithSummary {
                    WizardSummary(text: Money.format(balance, draft.currency), icons: icons, note: draft.name)
                } content: {
                    WizardQuestion(tr("Откуда эти деньги?"))
                    ForEach(MoneySource.allCases) { choice in
                        SourceRow(source: choice, on: source == choice) { source = choice }
                    }
                    sourceDetails
                }
            default:
                VStack(spacing: 10) {
                    WizardSummary(text: draft.name, icons: icons, note: draft.currency).padding(.horizontal, 16)
                    WizardQuestion(draft.kind.isDebt ? tr("Сколько вы должны?") : tr("Сколько на счёте?"),
                                   hint: tr("Можно оставить ноль."))
                        .padding(.horizontal, 12)
                    WizardAmount(text: $balanceText, currency: draft.currency, tint: negative ? Palette.expense : .primary) {
                        if !draft.kind.isDebt {
                            WizardChips(titles: [tr("Баланс отрицательный")], selected: negative ? 0 : -1) { _ in negative.toggle() }
                        }
                    }
                }
            }
        }
        .entryPanel(item: $addingCurrency, height: 420) { CurrencyForm(code: $0.code).appAppearance() }
        // A currency added from here is the one the account is wanted in.
        .onChange(of: book.currencies.map(\.code)) { old, new in
            if let added = new.first(where: { !old.contains($0) }) { draft.currency = added }
        }
        .onAppear {
            guard !started else { return }
            started = true
            draft.currency = book.baseCurrency
            draft.color = book.accounts.count
            var copy = book
            let other = copy.otherCategoryID(.income)
            if book.category(other)?.hidden == false { incomeCategoryID = other }
            let accounts = book.sortedAccounts()
            if accounts.count == 1 { fromID = accounts[0].id }
        }
    }

    @ViewBuilder private var sourceDetails: some View {
        switch source {
        case .existing:
            EmptyView()
        case .income:
            WizardCaption(tr("Категория"))
            CategoryTiles(kind: .income, selected: incomeCategoryID.map { [$0] } ?? [],
                          onPick: { incomeCategoryID = $0 }, onCreated: { incomeCategoryID = $0 })
        case .transfer:
            WizardCaption(tr("С какого счёта"))
            AccountTiles(selection: fromID) { fromID = $0 }
            // Another currency: what leaves the other account is counted at today's rate.
            if let from = book.account(fromID), from.currency != draft.currency {
                let taken = Money.format(book.convert(balance, from: draft.currency, to: from.currency), from.currency)
                Text("Спишется \(taken) по текущему курсу.").font(.app(.footnote)).foregroundStyle(Palette.note).padding(.horizontal, 4)
            }
        }
    }

    private var kindTiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(AccountKind.allCases) { kind in
                WizardTile(icon: kind.icon, tint: Palette.accent, name: kind.title, on: draft.kind == kind) {
                    draft.kind = kind
                    negative = kind.isDebt
                }
            }
        }
    }

    private var currencyChips: some View {
        let codes = book.currencies.map(\.code)
        return WrapLayout(spacing: 6) {
            WizardChips(titles: codes, selected: codes.firstIndex(of: draft.currency) ?? -1) { draft.currency = codes[$0] }
            Menu {
                ForEach(CurrencyCatalog.all.filter { !codes.contains($0.code) }) { entry in
                    Button("\(entry.code) · \(entry.name)") { addingCurrency = CurrencyEditorRequest(code: entry.code) }
                }
            } label: {
                Image(systemName: "plus")
                    .font(.app(size: 14, weight: .bold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 44, height: 37)
                    .background(Palette.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .accessibilityLabel("Добавить валюту")
        }
    }

    private func save() {
        var account = draft
        account.name = account.name.trimmingCharacters(in: .whitespaces)
        var money = OpeningMoney.existing
        if asksSource {
            switch source {
            case .existing: break
            case .income: money = .income(categoryID: incomeCategoryID)
            case .transfer: if let fromID { money = .transfer(from: fromID) }
            }
        }
        store.open(account, holding: balance, money: money)
        onCreated?(account.id)
    }
}
