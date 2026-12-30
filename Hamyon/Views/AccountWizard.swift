import SwiftUI

/// A new account is made in steps: the kind, the name and currency, what is on it. Saving asks where the money came from. Fixing one stays `AccountForm`.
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
    @State private var askingSource = false
    @State private var pickingAccount = false
    @State private var fromID: UUID?
    private let close = SheetCloser()

    private var book: Book { store.book }

    /// Money on a new account may have come today or from another account. Not asked while the book has no records:
    /// then everything on the accounts was there before.
    private var asksSource: Bool { balance > 0 && !draft.kind.isDebt && !book.records.isEmpty }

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
                     asksFirst: {
                         askingSource = asksSource
                         return askingSource
                     },
                     onSave: { save(.existing) }) { step in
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
        .appDialog(isPresented: $askingSource, title: tr("Откуда эти деньги?"),
                   message: tr("Если они были у вас раньше, в доходы они не попадут."), choices: sources)
        .sheet(isPresented: $pickingAccount) {
            if let fromID { finish(.transfer(from: fromID)) }
        } content: {
            SourceAccountSheet(currency: draft.currency) { fromID = $0 }.appAppearance()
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

    private var sources: [DialogChoice] {
        var choices = [DialogChoice(title: tr("Уже были"), icon: "clock.arrow.circlepath", kind: .primary) { finish(.existing) },
                       DialogChoice(title: tr("Записать доходом"), icon: "square.and.pencil", kind: .primary) { finish(.income) }]
        if !book.sortedAccounts().isEmpty {
            choices.append(DialogChoice(title: tr("Перевод с другого счёта"), icon: "arrow.left.arrow.right", kind: .primary) { pickingAccount = true })
        }
        return choices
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

    private func finish(_ money: OpeningMoney) {
        save(money)
        close()
    }

    private func save(_ money: OpeningMoney) {
        var account = draft
        account.name = account.name.trimmingCharacters(in: .whitespaces)
        store.open(account, holding: balance, money: money)
        onCreated?(account.id)
    }
}

/// The account the money was moved from: a tap is the answer.
private struct SourceAccountSheet: View {
    let currency: String
    let onPick: (UUID) -> Void

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FittedSheet {
                VStack(spacing: 10) {
                    if store.book.sortedAccounts().contains(where: { $0.currency != currency }) {
                        Text("Со счёта в другой валюте спишется по текущему курсу.")
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.note)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                    AccountTiles(selection: nil) { id in
                        onPick(id)
                        dismiss()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .navigationTitle(tr("С какого счёта?"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }
}
