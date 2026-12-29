import SwiftUI

/// One account: its balance, how it moved this month, and its records.
struct AccountDetailView: View {
    let accountID: UUID
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var period = Period(mode: .month)
    @State private var editing = false

    private var book: Book { store.book }

    var body: some View {
        if let account = book.account(accountID) {
            content(account)
        } else {
            EmptyHint(title: tr("Счёт удалён"), message: tr("Этого счёта больше нет."), icon: "trash")
                .background { AppBackground() }
        }
    }

    private func content(_ account: Account) -> some View {
        let records = book.records(matching: RecordFilter(range: period.range, accountIDs: [accountID]))
        let days = book.groupedByDay(records)
        let balances = store.cached("account.\(accountID)") { $0.runningBalances(of: accountID) }
        return List {
            ListSection {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 40)
                        VStack(alignment: .leading) {
                            Text(account.kind.title).font(.app(.subheadline)).foregroundStyle(Palette.note)
                            if account.excludedFromStats {
                                Label("Не входит в статистику", systemImage: "eye.slash").font(.app(.caption)).foregroundStyle(Palette.note)
                            }
                        }
                    }
                    HeroAmount(caption: tr("Баланс"), amount: book.balance(of: accountID), currency: account.currency)
                    if account.currency != book.baseCurrency {
                        Text("≈ \(Money.format(book.toBase(book.balance(of: accountID), account.currency), book.baseCurrency))")
                            .font(.app(.subheadline)).foregroundStyle(Palette.note)
                    }
                    if let expected = book.expected(on: accountID) {
                        Label("Ожидается: \(expected < 0 ? "−" : "+")\(Money.format(abs(expected), account.currency))", systemImage: "clock")
                            .font(.app(.subheadline)).monospacedDigit().foregroundStyle(Palette.note)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { editing = true }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Изменить счёт")
            }
            .cardRows()
            ListSection {
                PeriodBar(period: $period, latest: book.records(matching: RecordFilter(accountIDs: [accountID])).first?.date)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            if days.isEmpty {
                ListSection {
                    EmptyHint(title: tr("Нет записей"), message: tr("За этот период по счёту ничего не было."), icon: "tray",
                              actionTitle: tr("Новая запись")) { router.newRecord(accountID: accountID) }
                }
                .cardRows()
            }
            ForEach(days, id: \.day) { day in
                ListSection(day.day.dayTitle) {
                    ForEach(day.records) { record in
                        Button { router.open(record, in: book) } label: { RecordRow(record: record, book: book, accountID: accountID, balanceAfter: balances[record.id]) }
                            .buttonStyle(.plain)
                    }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(account.name)
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { editing = true } label: { Label("Изменить", systemImage: "pencil") }
            }
        }
        .addRecordButton(accountID: accountID)
        .entryPanel(isPresented: $editing, height: 700) {
            AccountForm(account: account, onDelete: { dismiss() }).appAppearance()
        }
    }
}

/// New or existing account.
struct AccountForm: View {
    let account: Account?
    var onDelete: () -> Void = {}
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var leaving = LeaveQuestion()
    @State private var draft = Account(name: "", currency: "TJS")
    @State private var balanceText = ""
    @State private var balanceNegative = false
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var confirmingDelete = false
    @State private var problem: String?

    private var book: Book { store.book }

    private var entry: [AnyHashable] { [draft, Money.parse(balanceText) ?? 0, balanceNegative] }

    var body: some View {
        FormChrome {
            Form {
                ListSection {
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Карта Алиф»"))
                        .accessibilityLabel("Название")
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.name.isEmpty)
                    Picker("Тип", selection: $draft.kind) {
                        ForEach(AccountKind.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                    }
                    Picker("Валюта", selection: $draft.currency) {
                        ForEach(book.currencies) { currency in
                            Text("\(currency.code) · \(CurrencyCatalog.name(currency.code))").tag(currency.code)
                        }
                    }
                    .disabled(account != nil && isUsed)
                } footer: {
                    if account == nil, book.currencies.count == 1 {
                        Text("Другие валюты добавляются в «Настройки» → «Валюты».")
                    }
                }
                .cardRows()
                ListSection {
                    AmountInput(title: account == nil ? tr("Начальный баланс") : tr("Баланс"), text: $balanceText,
                                tint: balanceNegative ? Palette.expense : Palette.income, currency: draft.currency,
                                keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
                    Toggle("Баланс отрицательный (долг по карте)", isOn: $balanceNegative)
                } header: {
                    Text(account == nil ? "Сколько было на счёте до первой записи" : "Сколько на счёте сейчас")
                } footer: {
                    if account != nil { Text("Здесь остаток со всеми записями. Если поменять, разница уйдёт в начальный баланс, новая запись не создаётся.") }
                }
                .cardRows()
                ListSection(tr("Цвет")) {
                    ColorChoice(selection: $draft.color)
                }
                .cardRows()
                ListSection {
                    Toggle("Не учитывать в статистике", isOn: $draft.excludedFromStats)
                    if account != nil {
                        Toggle("В архиве", isOn: $draft.archived)
                    }
                } footer: {
                    Text("Счёт вне статистики виден и работает, но не влияет на общий баланс и отчёты. Архивный счёт скрыт со всех списков, его записи остаются.")
                }
                .cardRows()
                if let account {
                    ListSection {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Удалить счёт", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                        .disabled(book.accounts.count <= 1)
                    } footer: {
                        if book.accounts.count <= 1 { Text("Последний счёт удалить нельзя.") }
                    }
                    .cardRows()
                    .appDialog(isPresented: $confirmingDelete, title: tr("Удалить «\(account.name)»?"),
                               message: confirmingDelete ? book.deletionMessage(account: account.id) : "",
                               choices: [DialogChoice(title: tr("Удалить вместе с записями"), icon: "trash") {
                                   store.delete(account: account.id)
                                   close()
                                   onDelete()
                               }])
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(account == nil ? tr("Новый счёт") : tr("Счёт")) {
                Button("Отмена") { leaving.cancel(entry) { close() } }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $balanceText, shown: $keypadShown)
            .leaveGuard($leaving, entry: entry, isNew: account == nil) { close() }
            .onFirstAppear {
                prepare()
                leaving.open(with: entry)
            }
            .alert(tr("Проверьте счёт"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    /// Amounts are kept in the currency of the account, so it cannot change under them.
    private var isUsed: Bool {
        book.records.contains { $0.accountID == draft.id || $0.toAccountID == draft.id }
            || book.planned.contains { $0.accountID == draft.id || $0.toAccountID == draft.id }
            || book.allLoans.contains { $0.accountID == draft.id } || book.debts.contains { $0.accountID == draft.id }
    }

    private func prepare() {
        if let account {
            draft = account
            // The balance as it is now, with the records; saving turns a change of it into the starting balance.
            let current = book.balance(of: account.id)
            balanceText = Money.editable(abs(current))
            balanceNegative = current < 0
        } else {
            draft = Account(name: "", currency: book.baseCurrency, color: book.accounts.count)
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { problem = tr("Введите название счёта."); return }
        let amount: Minor
        if balanceText.trimmingCharacters(in: .whitespaces).isEmpty {
            amount = 0
        } else if let parsed = Money.parse(balanceText) {
            amount = parsed
        } else {
            problem = tr("Начальный баланс введён неверно.")
            return
        }
        var account = draft
        account.name = name
        let entered = balanceNegative ? -amount : amount
        if let existing = self.account {
            // The entered figure is the balance now: the difference to the current one moves the starting balance.
            account.initialBalance = existing.initialBalance + (entered - book.balance(of: existing.id))
        } else {
            account.initialBalance = entered
        }
        store.save(account)
        close()
    }
}
