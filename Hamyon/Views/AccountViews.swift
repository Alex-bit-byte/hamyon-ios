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
            EmptyHint(title: "Счёт удалён", message: "Этого счёта больше нет.", icon: "trash")
                .background { AppBackground() }
        }
    }

    private func content(_ account: Account) -> some View {
        let records = book.records(matching: RecordFilter(range: period.range, accountIDs: [accountID]))
        let days = book.groupedByDay(records)
        let balances = book.runningBalances(of: accountID)
        return List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 40)
                        VStack(alignment: .leading) {
                            Text(account.kind.title).font(.app(.subheadline)).foregroundStyle(.secondary)
                            if account.excludedFromStats {
                                Label("Не входит в статистику", systemImage: "eye.slash").font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    HeroAmount(caption: "Баланс", amount: book.balance(of: accountID), currency: account.currency)
                    if account.currency != book.baseCurrency {
                        Text("≈ \(Money.format(book.toBase(book.balance(of: accountID), account.currency), book.baseCurrency))")
                            .font(.app(.subheadline)).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { editing = true }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Изменить счёт")
            }
            .cardRows()
            Section {
                PeriodBar(period: $period)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            if days.isEmpty {
                Section {
                    EmptyHint(title: "Нет записей", message: "За этот период по счёту ничего не было.", icon: "tray",
                              actionTitle: "Новая запись") { router.newRecord(accountID: accountID) }
                }
                .cardRows()
            }
            ForEach(days, id: \.day) { day in
                Section(day.day.dayTitle) {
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
    @State private var draft = Account(name: "", currency: "TJS")
    @State private var balanceText = ""
    @State private var balanceNegative = false
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var confirmingDelete = false
    @State private var problem: String?

    private var book: Book { store.book }

    var body: some View {
        FormChrome {
            Form {
                Section {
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
                    .disabled(account != nil && book.records.contains { $0.accountID == draft.id || $0.toAccountID == draft.id })
                } footer: {
                    if account == nil, book.currencies.count == 1 {
                        Text("Другие валюты добавляются в «Настройки» → «Валюты».")
                    }
                }
                .cardRows()
                Section {
                    AmountInput(title: account == nil ? "Начальный баланс" : "Баланс", text: $balanceText,
                                tint: balanceNegative ? Palette.expense : Palette.income, currency: draft.currency,
                                keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
                    Toggle("Баланс отрицательный (долг по карте)", isOn: $balanceNegative)
                } header: {
                    Text(account == nil ? "Сколько было на счёте до первой записи" : "Сколько на счёте сейчас")
                } footer: {
                    if account != nil { Text("Здесь остаток со всеми записями. Если поменять, разница уйдёт в начальный баланс, новая запись не создаётся.") }
                }
                .cardRows()
                Section("Цвет") {
                    ColorChoice(selection: $draft.color)
                }
                .cardRows()
                Section {
                    Toggle("Не учитывать в статистике", isOn: $draft.excludedFromStats)
                    if account != nil {
                        Toggle("В архиве", isOn: $draft.archived)
                    }
                } footer: {
                    Text("Счёт вне статистики виден и работает, но не влияет на общий баланс и отчёты. Архивный счёт скрыт со всех списков, его записи остаются.")
                }
                .cardRows()
                if let account {
                    Section {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Удалить счёт", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                        .disabled(book.accounts.count <= 1)
                    } footer: {
                        if book.accounts.count <= 1 { Text("Последний счёт удалить нельзя.") }
                    }
                    .cardRows()
                    .appDialog(isPresented: $confirmingDelete, title: "Удалить «\(account.name)»?",
                               message: deleteMessage(account),
                               choices: [DialogChoice(title: "Удалить вместе с записями", icon: "trash") {
                                   store.delete(account: account.id)
                                   close()
                                   onDelete()
                               }])
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(account == nil ? "Новый счёт" : "Счёт") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $balanceText, shown: $keypadShown)
            .onAppear(perform: prepare)
            .alert("Проверьте счёт", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("Понятно", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private func deleteMessage(_ account: Account) -> String {
        let all = book.records.filter { $0.accountID == account.id || $0.toAccountID == account.id }
        let transfers = all.filter { $0.type == .transfer && $0.toAccountID != nil && $0.toAccountID != $0.accountID }.count
        let count = all.count - transfers
        var parts: [String] = []
        if count > 0 { parts.append("Вместе со счётом удалятся его записи: \(count).") }
        if transfers > 0 { parts.append("Переводы на другие счета и с них (\(transfers)) останутся там доходом или расходом, остатки этих счетов не изменятся.") }
        return parts.isEmpty ? "Записей по счёту нет." : parts.joined(separator: " ") + " Это нельзя отменить."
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
        guard !name.isEmpty else { problem = "Введите название счёта."; return }
        let amount: Minor
        if balanceText.trimmingCharacters(in: .whitespaces).isEmpty {
            amount = 0
        } else if let parsed = Money.parse(balanceText) {
            amount = parsed
        } else {
            problem = "Начальный баланс введён неверно."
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
