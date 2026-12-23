import SwiftUI

// MARK: - Goals

struct GoalSummary: View {
    let goal: Goal
    let currency: String

    /// Reached: the money was saved and taken out.
    private var done: Bool { goal.state == .reached }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(AppColors.color(goal.color).opacity(0.18), lineWidth: 6)
                Circle().trim(from: 0, to: done ? 1 : Book.progress(of: goal))
                    .stroke(AppColors.color(goal.color), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: goal.icon).font(.app(size: 16, weight: .semibold)).foregroundStyle(AppColors.color(goal.color))
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(goal.name).font(.rowTitle).lineLimit(1)
                if done {
                    Text("Достигнута · \(Money.format(goal.target, currency))")
                        .font(.app(.footnote)).foregroundStyle(.secondary).monospacedDigit()
                } else {
                    Text("\(Money.format(goal.saved, currency)) из \(Money.format(goal.target, currency))")
                        .font(.app(.footnote)).foregroundStyle(.secondary).monospacedDigit()
                    if let monthly = Book.monthlyNeeded(for: goal), goal.state == .active {
                        Text("Откладывать \(Money.format(monthly, currency)) в месяц").font(.app(.caption)).foregroundStyle(Palette.savingsButton)
                    }
                }
            }
            Spacer()
            if done {
                Image(systemName: "checkmark.circle.fill").font(.app(.title2)).foregroundStyle(Palette.income)
                    .accessibilityLabel("Достигнута")
            } else {
                Text("\(Int((Book.progress(of: goal) * 100).rounded())) %").font(.app(.headline).monospacedDigit())
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct GoalsView: View {
    @Environment(Store.self) private var store
    @State private var editing: GoalEditorRequest?
    @State private var paywall: PlusFeature?
    @State private var depositing: Goal?
    /// A full goal's window only takes money out.
    @State private var withdrawOnly = false
    @State private var deleting: Goal?

    var body: some View {
        let book = store.book
        List {
            if book.goals.isEmpty {
                Section {
                    EmptyHint(title: "Целей нет", message: "Машина, отпуск, подушка безопасности: задайте сумму и дату, приложение посчитает, сколько откладывать.",
                              icon: "flag", actionTitle: "Новая цель") { Entitlements.shared.attempt(.goals, in: book, paywall: { paywall = $0 }) { editing = GoalEditorRequest(goal: nil) } }
                }
                .cardRows()
            }
            ForEach(GoalState.allCases) { state in
                let goals = book.goals.filter { $0.state == state }
                if !goals.isEmpty {
                    Section(state.title) {
                        ForEach(goals) { goal in
                            VStack(spacing: 10) {
                                Button { editing = GoalEditorRequest(goal: goal) } label: {
                                    GoalSummary(goal: goal, currency: book.baseCurrency)
                                }
                                .buttonStyle(.plain)
                                // In plain sight under the goal: a swipe or a long press is easy to miss.
                                // A reached goal has no button: "Повторить" and "Удалить" are in its long-press menu.
                                if goal.state == .reached {
                                    EmptyView()
                                } else if goal.isFull {
                                    // Nothing left to add: the money can be taken out.
                                    rowButton("Снять", icon: nil, tint: Palette.income) { withdrawOnly = true; depositing = goal }
                                        .accessibilityLabel("Снять с цели «\(goal.name)»")
                                } else {
                                    rowButton("Внести", icon: "plus", tint: Palette.savingsButton) { withdrawOnly = false; depositing = goal }
                                        .accessibilityLabel("Внести в цель «\(goal.name)»")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                if goal.state != .reached, !goal.isFull {
                                    Button { withdrawOnly = false; depositing = goal } label: { Label("Внести", systemImage: "plus") }.tint(Palette.savingsButton)
                                }
                            }
                            .deleteSwipe { deleting = goal }
                            .contextMenu {
                                if goal.state == .reached {
                                    Button { Entitlements.shared.attempt(.goals, in: book, paywall: { paywall = $0 }) { store.repeatGoal(goal.id) } } label: { Label("Повторить", systemImage: "arrow.clockwise") }
                                    Button(role: .destructive) { deleting = goal } label: { Label("Удалить", systemImage: "trash") }
                                } else {
                                    Button { withdrawOnly = goal.isFull; depositing = goal } label: {
                                        Label(goal.isFull ? "Снять" : "Внести или снять", systemImage: "plus.forwardslash.minus")
                                    }
                                    if goal.state == .active {
                                        Button { var changed = goal; changed.state = .paused; store.save(changed) } label: { Label("Пауза", systemImage: "pause") }
                                    } else if goal.state == .paused {
                                        Button { var changed = goal; changed.state = .active; store.save(changed) } label: { Label("Продолжить", systemImage: "play") }
                                    }
                                }
                            }
                        }
                    }
                    .cardRows()
                }
            }
        }
        .appListStyle()
        .pullToAdd { Entitlements.shared.attempt(.goals, in: store.book, paywall: { paywall = $0 }) { editing = GoalEditorRequest(goal: nil) } }
        .navigationTitle("Цели")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Entitlements.shared.attempt(.goals, in: book, paywall: { paywall = $0 }) { editing = GoalEditorRequest(goal: nil) } } label: { Label("Новая цель", systemImage: "plus") }
            }
        }
        .entryPanel(item: $editing, height: 760) { GoalScreen(goal: $0.goal).appAppearance() }
        .paywall($paywall)
        .entryPanel(item: $depositing, height: 520) { GoalDeposit(goal: $0, withdrawOnly: withdrawOnly).appAppearance() }
        .appDialog(item: $deleting, title: { "Удалить цель «\($0.name)»?" }, message: { _ in "Это нельзя отменить." },
                   choices: { goal in [DialogChoice(title: "Удалить", icon: "trash") { store.delete(goal: goal.id) }] })
    }

    /// A wide button under a goal.
    private func rowButton(_ title: String, icon: String?, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let icon { Label(title, systemImage: icon) } else { Text(title) }
            }
            .font(.app(.subheadline).weight(.semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct GoalEditorRequest: Identifiable {
    let id = UUID()
    let goal: Goal?
}

/// Put money towards a goal, or take some back.
struct GoalDeposit: View {
    let goal: Goal
    /// For a goal that is already full: no "Внести", and a button that takes everything out.
    var withdrawOnly = false
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var amountText = ""
    @State private var keypadShown = true
    @State private var withdrawing = false
    /// The account the money comes from, or goes back to. Nil only marks the sum, without moving money.
    @State private var accountID: UUID?

    var body: some View {
        FormChrome {
            Form {
                Section {
                    if !withdrawOnly {
                        Picker("Действие", selection: $withdrawing) {
                            Text("Внести").tag(false)
                            Text("Снять").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    AmountInput(title: withdrawOnly ? "Сколько снять" : "Сумма", text: $amountText, tint: withdrawing ? Palette.expense : Palette.savingsButton,
                                currency: store.book.baseCurrency, keypadShown: $keypadShown)
                    Picker(withdrawing ? "На счёт" : "Со счёта", selection: $accountID) {
                        Text("Не двигать деньги").tag(UUID?.none)
                        ForEach(store.book.sortedAccounts()) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                } footer: {
                    Text((withdrawOnly
                          ? "Цель накоплена. Снимите часть, и она вернётся в активные, или снимите всё, чтобы отметить её достигнутой. "
                          : "")
                         + (accountID == nil
                            ? "Без счёта это только отметка суммы: деньги нигде не списываются."
                            : (withdrawing ? "Сумма придёт на выбранный счёт записью дохода." : "Сумма спишется с выбранного счёта записью расхода.")))
                }
                .cardRows()
                if withdrawOnly {
                    Section {
                        Button { store.completeGoal(goal.id, accountID: accountID); close() } label: {
                            Label("Снять полностью", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                    } footer: {
                        Text("Цель перейдёт в «Достигнутые». Её можно будет повторить или удалить.")
                    }
                    .cardRows()
                }
                Section { GoalSummary(goal: goal, currency: store.book.baseCurrency) }.cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(goal.name) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Готово") {
                        if let amount = Money.parse(amountText), amount > 0 {
                            store.addToGoal(goal.id, amount: withdrawing ? -amount : amount, accountID: accountID)
                        }
                        close()
                    }
                    .keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .onAppear {
                if withdrawOnly { withdrawing = true }
                accountID = store.book.sortedAccounts().first?.id
            }
        }
    }
}

struct GoalForm: View {
    let goal: Goal?
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = Goal(name: "", target: 0)
    @State private var targetText = ""
    @State private var savedText = ""
    @State private var hasDate = false
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var confirmingDelete = false
    @State private var problem: String?

    var body: some View {
        let currency = store.book.baseCurrency
        FormChrome {
            Form {
                Section {
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Отпуск»"))
                        .accessibilityLabel("Название")
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.name.isEmpty)
                    AmountInput(title: "Нужно накопить", text: $targetText, tint: Palette.savingsButton, currency: currency, keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
                    HStack {
                        Text("Уже есть")
                        TextField("", text: $savedText, prompt: Text("0"))
                            .amountOnly($savedText)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                    Toggle("Желаемая дата", isOn: $hasDate)
                    if hasDate {
                        DatePicker("К дате", selection: Binding(get: { draft.desiredDate ?? .now }, set: { draft.desiredDate = $0 }), displayedComponents: .date)
                    }
                    // "Reached" is set by taking everything out of a full goal, not picked here.
                    if goal != nil, draft.state != .reached {
                        Picker("Состояние", selection: $draft.state) {
                            ForEach([GoalState.active, .paused]) { Text($0.title).tag($0) }
                        }
                    }
                }
                .cardRows()
                Section("Значок") { IconChoice(selection: $draft.icon, tint: AppColors.color(draft.color)) }.cardRows()
                Section("Цвет") { ColorChoice(selection: $draft.color) }.cardRows()
                Section { TextField("Заметка", text: $draft.note, axis: .vertical) }.cardRows()
                if let goal {
                    Section {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Удалить цель", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                    }
                    .cardRows()
                    .appDialog(isPresented: $confirmingDelete, title: "Удалить цель «\(goal.name)»?",
                               choices: [DialogChoice(title: "Удалить", icon: "trash") { store.delete(goal: goal.id); close() }])
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(goal == nil ? "Новая цель" : "Цель") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $targetText, shown: $keypadShown)
            .onAppear {
                if let goal {
                    draft = goal
                    targetText = Money.editable(goal.target)
                    savedText = Money.editable(goal.saved)
                    hasDate = goal.desiredDate != nil
                } else {
                    draft.color = store.book.goals.count + 2
                }
            }
            .alert("Проверьте цель", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("Понятно", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { problem = "Введите название."; return }
        guard let target = Money.parse(targetText), target > 0 else { problem = "Введите сумму цели больше нуля."; return }
        let saved = savedText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Money.parse(savedText)
        guard let saved else { problem = "«Уже есть» введено неверно."; return }
        var goal = draft
        goal.name = name
        goal.target = target
        goal.saved = saved
        if !hasDate { goal.desiredDate = nil }
        store.save(goal)
        close()
    }
}

// MARK: - Debts

struct DebtsView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var paywall: PlusFeature?
    @State private var deleting: Debt?

    var body: some View {
        let book = store.book
        List {
            if book.debts.isEmpty {
                Section {
                    EmptyHint(title: "Долгов нет", message: "Отмечайте, кому дали в долг и у кого взяли. Возвраты уменьшают остаток.",
                              icon: "arrow.left.arrow.right", actionTitle: "Новый долг") { Entitlements.shared.attempt(.debts, in: book, paywall: { paywall = $0 }) { adding = true } }
                }
                .cardRows()
            }
            ForEach(DebtDirection.allCases) { direction in
                let active = book.debts.filter { $0.direction == direction && $0.state == .active }
                if !active.isEmpty {
                    Section {
                        ForEach(active) { debt in
                            NavigationLink { DebtDetailView(debtID: debt.id) } label: { DebtRow(debt: debt, book: book) }
                                .deleteSwipe { deleting = debt }
                        }
                    } header: {
                        HStack {
                            Text(direction.title)
                            Spacer()
                            let total = active.reduce(Minor(0)) { $0 + book.toBase(book.remaining($1), book.currency(of: $1.accountID)) }
                            Text(Money.format(total, book.baseCurrency)).monospacedDigit()
                        }
                    }
                    .cardRows()
                }
            }
            let closed = book.debts.filter { $0.state != .active }
            if !closed.isEmpty {
                Section("Закрытые") {
                    ForEach(closed) { debt in
                        NavigationLink { DebtDetailView(debtID: debt.id) } label: { DebtRow(debt: debt, book: book) }
                            .deleteSwipe { deleting = debt }
                    }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .pullToAdd { Entitlements.shared.attempt(.debts, in: store.book, paywall: { paywall = $0 }) { adding = true } }
        .navigationTitle("Долги")
        .inlineTitle()
        .appDialog(item: $deleting, title: { "Удалить долг «\($0.person)»?" }, message: { _ in "Уже сделанные записи останутся." },
                   choices: { debt in [DialogChoice(title: "Удалить", icon: "trash") { store.delete(debt: debt.id) }] })
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button { Entitlements.shared.attempt(.debts, in: book, paywall: { paywall = $0 }) { adding = true } } label: { Label("Новый долг", systemImage: "plus") } }
        }
        .entryPanel(isPresented: $adding, height: 720) { DebtScreen(debt: nil).appAppearance() }
        .paywall($paywall)
    }
}

struct DebtRow: View {
    let debt: Debt
    let book: Book

    var body: some View {
        let currency = book.currency(of: debt.accountID)
        let overdue = debt.state == .active && (debt.dueDate.map { $0 < Date.now.startOfDay } ?? false)
        HStack(spacing: 12) {
            IconBadge(icon: debt.direction == .lent ? "arrow.up.forward" : "arrow.down.backward",
                      tint: debt.direction == .lent ? Palette.loan : Palette.balance, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(debt.person).font(.rowTitle).lineLimit(1)
                Group {
                    switch debt.state {
                    case .active:
                        if let due = debt.dueDate { Text("Вернуть до \(due.shortDate)") } else { Text(debt.direction.verb) }
                    case .closed: Text("Закрыт")
                    case .forgiven: Text("Прощён")
                    }
                }
                .font(.app(.footnote))
                .foregroundStyle(overdue ? Palette.expense : .secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(Money.format(book.remaining(debt), currency)).fontWeight(.semibold).monospacedDigit()
                Text("из \(Money.format(debt.amount, currency))").font(.app(.caption)).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct DebtDetailView: View {
    let debtID: UUID
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var repaying = false
    @State private var confirming: DebtAction?

    enum DebtAction: Identifiable {
        case close, forgive, delete
        var id: Self { self }
    }

    var body: some View {
        let book = store.book
        if let debt = book.debts.first(where: { $0.id == debtID }) {
            let currency = book.currency(of: debt.accountID)
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(debt.direction == .lent ? "\(debt.person) должен вам" : "Вы должны: \(debt.person)")
                            .font(.app(.subheadline).weight(.semibold)).foregroundStyle(.secondary)
                        HeroAmount(caption: "Осталось", amount: book.remaining(debt), currency: currency)
                        ProgressBar(value: debt.amount > 0 ? Double(book.repaid(debt)) / Double(debt.amount) : 0, warnAt: 2, tint: Palette.income)
                        AmountLine(title: "Сумма долга", amount: Money.double(debt.amount))
                        AmountLine(title: "Возвращено", amount: Money.double(book.repaid(debt)), tint: Palette.income)
                        if let due = debt.dueDate { HStack { Text("Срок").foregroundStyle(.secondary); Spacer(); Text(due.shortDate) } }
                        if !debt.note.isEmpty { Text(debt.note).foregroundStyle(.secondary) }
                    }
                }
                .cardRows()
                if debt.state == .active {
                    Section {
                        Button { repaying = true } label: { Label(debt.direction == .lent ? "Получить часть долга" : "Вернуть часть долга", systemImage: "arrow.uturn.backward.circle") }
                        if debt.direction == .lent {
                            Button { confirming = .forgive } label: { Label("Простить долг", systemImage: "heart") }
                        }
                        Button { confirming = .close } label: { Label("Закрыть долг", systemImage: "checkmark.seal") }
                    }
                    .cardRows()
                } else {
                    Section {
                        Button { store.setState(.active, debt: debt.id) } label: { Label("Открыть снова", systemImage: "arrow.counterclockwise") }
                    }
                    .cardRows()
                }
                Section("Возвраты") {
                    let repayments = book.repayments(of: debt)
                    if repayments.isEmpty { Text("Пока ничего не вернули").foregroundStyle(.secondary) }
                    ForEach(repayments) { record in
                        Button { router.edit(record) } label: { RecordRow(record: record, book: book) }.buttonStyle(.plain)
                    }
                }
                .cardRows()
                Section {
                    Button(role: .destructive) { confirming = .delete } label: {
                        Label("Удалить долг", systemImage: "trash").foregroundStyle(Palette.expense)
                    }
                }
                .cardRows()
            }
            .appListStyle()
            .navigationTitle(debt.person)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .automatic) { Button { editing = true } label: { Label("Изменить", systemImage: "pencil") } }
            }
            .entryPanel(isPresented: $editing, height: 720) { DebtScreen(debt: debt).appAppearance() }
            .entryPanel(isPresented: $repaying, height: 560) { RepaymentForm(debt: debt).appAppearance() }
            .appDialog(item: $confirming, title: { action in
                switch action {
                case .close: "Закрыть долг?"
                case .forgive: "Простить долг?"
                case .delete: "Удалить долг?"
                }
            }, message: { action in
                switch action {
                case .close: "Долг уйдёт в закрытые. Баланс не изменится."
                case .forgive: "Остаток не вернётся, баланс счёта не изменится. Долг уйдёт в закрытые."
                case .delete: "Долг исчезнет из списка. Записи о выдаче и возвратах останутся обычными записями."
                }
            }) { action in
                switch action {
                case .close: [DialogChoice(title: "Закрыть", icon: "checkmark.seal", kind: .primary) { store.setState(.closed, debt: debt.id) }]
                case .forgive: [DialogChoice(title: "Простить", icon: "heart", kind: .primary) { store.setState(.forgiven, debt: debt.id) }]
                case .delete: [DialogChoice(title: "Удалить", icon: "trash") { store.delete(debt: debt.id); dismiss() }]
                }
            }
        } else {
            EmptyHint(title: "Долг удалён", message: "", icon: "trash")
        }
    }
}

struct DebtForm: View {
    let debt: Debt?
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = Debt(direction: .lent, person: "", accountID: UUID(), amount: 0, date: .now)
    @State private var amountText = ""
    @State private var hasDue = false
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var problem: String?

    var body: some View {
        let book = store.book
        FormChrome {
            Form {
                Section {
                    Picker("Направление", selection: $draft.direction) {
                        ForEach(DebtDirection.allCases) { Text($0.verb).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(debt != nil)
                    TextField(draft.direction == .lent ? "Кому" : "У кого", text: $draft.person)
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.person.isEmpty)
                    AmountInput(title: "Сумма", text: $amountText, tint: draft.direction == .lent ? Palette.loan : Palette.balance,
                                currency: book.currency(of: draft.accountID), keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
                    Picker(draft.direction == .lent ? "С какого счёта" : "На какой счёт", selection: $draft.accountID) {
                        ForEach(book.sortedAccounts()) { Text($0.name).tag($0.id) }
                    }
                    DatePicker("Дата", selection: $draft.date, displayedComponents: .date)
                    Toggle("Срок возврата", isOn: $hasDue)
                    if hasDue {
                        DatePicker("Вернуть до", selection: Binding(get: { draft.dueDate ?? .now }, set: { draft.dueDate = $0 }), displayedComponents: .date)
                    }
                    TextField("За что", text: $draft.note, axis: .vertical)
                } footer: {
                    Text(draft.direction == .lent
                         ? "Сумма уйдёт со счёта расходом в категории «Долги и займы»; возвраты придут доходом."
                         : "Сумма придёт на счёт доходом в категории «Долги и займы»; возвраты уйдут расходом.")
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(debt == nil ? "Новый долг" : "Долг") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .onAppear {
                if let debt {
                    draft = debt
                    amountText = Money.editable(debt.amount)
                    hasDue = debt.dueDate != nil
                } else if let first = book.sortedAccounts().first {
                    draft.accountID = first.id
                }
            }
            .alert("Проверьте долг", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("Понятно", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private func save() {
        let person = draft.person.trimmingCharacters(in: .whitespaces)
        guard !person.isEmpty else { problem = "Укажите, кто должен или кому."; return }
        guard let amount = Money.parse(amountText), amount > 0 else { problem = "Введите сумму больше нуля."; return }
        guard store.book.account(draft.accountID) != nil else { problem = "Выберите счёт."; return }
        var debt = draft
        debt.person = person
        debt.amount = amount
        if !hasDue { debt.dueDate = nil }
        store.save(debt)
        close()
    }
}

struct RepaymentForm: View {
    let debt: Debt
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var amountText = ""
    @State private var accountID = UUID()
    @State private var date = Date.now
    @State private var keypadShown = true

    var body: some View {
        let book = store.book
        FormChrome {
            Form {
                Section {
                    AmountInput(title: debt.direction == .lent ? "Сколько получили" : "Сколько вернули", text: $amountText, tint: Book.repaymentType(debt.direction).tint,
                                currency: book.currency(of: accountID), keypadShown: $keypadShown)
                    Picker(debt.direction == .lent ? "На счёт" : "Со счёта", selection: $accountID) {
                        ForEach(book.sortedAccounts()) { Text($0.name).tag($0.id) }
                    }
                    DatePicker("Дата", selection: $date)
                } footer: {
                    Text((debt.direction == .lent ? "Осталось получить: " : "Осталось вернуть: ") + Money.format(book.remaining(debt), book.currency(of: debt.accountID))
                         + ". Часть можно вносить сколько угодно раз, каждый раз с нужного счёта.")
                }
                .cardRows()
                Section {
                    Button(debt.direction == .lent ? "Получили всё" : "Вернули всё") { amountText = Money.editable(book.remaining(debt)) }
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(debt.direction == .lent ? "Получение долга" : "Возврат долга") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") {
                        if let amount = Money.parse(amountText), amount > 0 {
                            store.addRepayment(to: debt.id, amount: amount, accountID: accountID, date: date)
                            close()
                        }
                    }
                    .keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .onAppear { accountID = debt.accountID }
        }
    }
}
