import SwiftUI

/// A new account is made in steps: the kind, the name and currency, what is on it. Fixing one stays `AccountForm`.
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

private struct AccountWizard: View {
    var onCreated: ((UUID) -> Void)?

    @Environment(Store.self) private var store
    @State private var draft = Account(name: "", currency: "TJS")
    @State private var balanceText = ""
    @State private var negative = false
    @State private var addingCurrency: CurrencyEditorRequest?
    @State private var started = false

    private var book: Book { store.book }

    private var balance: Minor {
        let amount = Money.parse(balanceText) ?? 0
        return negative ? -amount : amount
    }

    var body: some View {
        let icons = [(draft.kind.icon, draft.color)]
        WizardScreen(firstTitle: tr("Новый счёт"), title: tr("Счёт"), count: 3, saveTitle: tr("Создать счёт"),
                     dirty: !draft.name.isEmpty || !balanceText.isEmpty,
                     problemTitle: tr("Проверьте счёт"),
                     problem: { step in
                         if step == 1, draft.name.trimmingCharacters(in: .whitespaces).isEmpty { return tr("Введите название счёта.") }
                         if step == 2, !balanceText.isEmpty, Money.parse(balanceText) == nil { return tr("Баланс введён неверно.") }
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
            default:
                VStack(spacing: 10) {
                    WizardSummary(text: draft.name, icons: icons, note: draft.currency).padding(.horizontal, 16)
                    WizardQuestion(draft.kind.isDebt ? tr("Сколько вы должны?") : tr("Сколько на счёте?"),
                                   hint: tr("Остаток до первой записи. Можно оставить ноль."))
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
        account.initialBalance = balance
        store.save(account)
        onCreated?(account.id)
    }
}
