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
                        .font(.app(.footnote)).foregroundStyle(Palette.note).monospacedDigit()
                } else {
                    Text("\(Money.format(goal.saved, currency)) из \(Money.format(goal.target, currency))")
                        .font(.app(.footnote)).foregroundStyle(Palette.note).monospacedDigit()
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
    @State private var adding = false
    @State private var paywall: PlusFeature?
    @State private var depositing: Goal?
    /// A full goal's window only takes money out.
    @State private var withdrawOnly = false
    @State private var deleting: Goal?

    var body: some View {
        let book = store.book
        List {
            if book.goals.isEmpty {
                ListSection {
                    EmptyHint(title: tr("Целей нет"), message: tr("Машина, отпуск, подушка безопасности: задайте сумму и дату, приложение посчитает, сколько откладывать."),
                              icon: "flag", actionTitle: tr("Новая цель")) { Entitlements.shared.attempt(.goals, in: book, paywall: { paywall = $0 }) { adding = true } }
                }
                .cardRows()
            }
            ForEach(GoalState.allCases) { state in
                let goals = book.goals.filter { $0.state == state }
                if !goals.isEmpty {
                    ListSection(state.title) {
                        ForEach(goals) { goal in
                            VStack(spacing: 10) {
                                NavigationLink { GoalDetailView(goalID: goal.id) } label: {
                                    GoalSummary(goal: goal, currency: book.baseCurrency)
                                }
                                // In plain sight under the goal: a swipe or a long press is easy to miss.
                                // A reached goal has no button: "Повторить" and "Удалить" are in its long-press menu.
                                if goal.state == .reached {
                                    EmptyView()
                                } else if goal.isFull {
                                    // Nothing left to add: the money can be taken out.
                                    rowButton(tr("Снять"), icon: nil, tint: Palette.income) { withdrawOnly = true; depositing = goal }
                                        .accessibilityLabel("Снять с цели «\(goal.name)»")
                                } else {
                                    rowButton(tr("Внести"), icon: "plus", tint: Palette.savingsButton) { withdrawOnly = false; depositing = goal }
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
        .pullToAdd { Entitlements.shared.attempt(.goals, in: store.book, paywall: { paywall = $0 }) { adding = true } }
        .navigationTitle(tr("Цели"))
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Entitlements.shared.attempt(.goals, in: book, paywall: { paywall = $0 }) { adding = true } } label: { Label("Новая цель", systemImage: "plus") }
            }
        }
        .entryPanel(isPresented: $adding, height: 760) { GoalScreen(goal: nil).appAppearance() }
        .paywall($paywall)
        .entryPanel(item: $depositing, height: 520) { GoalDeposit(goal: $0, withdrawOnly: withdrawOnly).appAppearance() }
        .appDialog(item: $deleting, title: { tr("Удалить цель «\($0.name)»?") }, message: { _ in tr("Это нельзя отменить.") },
                   choices: { goal in [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(goal: goal.id) }] })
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

/// Put money towards a goal, or take some back.
struct GoalDeposit: View {
    let goal: Goal
    /// For a goal that is already full: no "Внести", and a button that takes everything out.
    var withdrawOnly = false
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var leaving = LeaveQuestion()
    @State private var amountText = ""
    @State private var keypadShown = true
    @State private var withdrawing = false
    /// The account the money comes from, or goes back to. Nil only marks the sum, without moving money.
    @State private var accountID: UUID?

    private var entry: [AnyHashable] { [Money.parse(amountText) ?? 0] }

    var body: some View {
        FormChrome {
            Form {
                ListSection {
                    if !withdrawOnly {
                        SegmentedChoice(tr("Действие"), selection: $withdrawing, options: [(false, tr("Внести")), (true, tr("Снять"))])
                    }
                    AmountInput(title: withdrawOnly ? tr("Сколько снять") : tr("Сумма"), text: $amountText, tint: withdrawing ? Palette.expense : Palette.savingsButton,
                                currency: store.book.baseCurrency, keypadShown: $keypadShown)
                    Picker(withdrawing ? "На счёт" : "Со счёта", selection: $accountID) {
                        Text("Не двигать деньги").tag(UUID?.none)
                        ForEach(store.book.sortedAccounts()) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                } footer: {
                    Text((withdrawOnly
                          ? tr("Цель накоплена. Снимите часть, и она вернётся в активные, или снимите всё, чтобы отметить её достигнутой.") + " "
                          : "")
                         + (accountID == nil
                            ? tr("Без счёта это только отметка суммы: деньги нигде не списываются.")
                            : (withdrawing ? tr("Сумма придёт на выбранный счёт записью дохода.") : tr("Сумма спишется с выбранного счёта записью расхода."))))
                }
                .cardRows()
                if withdrawOnly {
                    ListSection {
                        Button { store.completeGoal(goal.id, accountID: accountID); close() } label: {
                            Label("Снять полностью", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity)
                        }
                    } footer: {
                        Text("Цель перейдёт в «Достигнутые». Её можно будет повторить или удалить.")
                    }
                    .cardRows()
                }
                ListSection { GoalSummary(goal: goal, currency: store.book.baseCurrency) }.cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(goal.name) {
                Button("Отмена") { leaving.cancel(entry) { close() } }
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
            .leaveGuard($leaving, entry: entry, isNew: true) { close() }
            .onAppear {
                if withdrawOnly { withdrawing = true }
                accountID = store.book.sortedAccounts().first?.id
                leaving.open(with: entry)
            }
        }
    }
}

struct GoalForm: View {
    let goal: Goal?
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var leaving = LeaveQuestion()
    @State private var draft = Goal(name: "", target: 0)
    @State private var targetText = ""
    @State private var savedText = ""
    @State private var hasDate = false
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var problem: String?

    private var entry: [AnyHashable] { [draft, Money.parse(targetText) ?? 0, Money.parse(savedText) ?? 0, hasDate] }

    var body: some View {
        let currency = store.book.baseCurrency
        FormChrome {
            Form {
                ListSection {
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Отпуск»"))
                        .accessibilityLabel("Название")
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.name.isEmpty)
                    AmountInput(title: tr("Нужно накопить"), text: $targetText, tint: Palette.savingsButton, currency: currency, keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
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
                ListSection(tr("Значок")) { IconChoice(selection: $draft.icon, tint: AppColors.color(draft.color)) }.cardRows()
                ListSection(tr("Цвет")) { ColorChoice(selection: $draft.color) }.cardRows()
                ListSection { TextField("Заметка", text: $draft.note, axis: .vertical) }.cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(goal == nil ? tr("Новая цель") : tr("Цель")) {
                Button("Отмена") { leaving.cancel(entry) { close() } }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $targetText, shown: $keypadShown)
            .leaveGuard($leaving, entry: entry, isNew: goal == nil) { close() }
            .onFirstAppear {
                if let goal {
                    draft = goal
                    targetText = Money.editable(goal.target)
                    savedText = Money.editable(goal.saved)
                    hasDate = goal.desiredDate != nil
                } else {
                    draft.color = store.book.goals.count + 2
                }
                leaving.open(with: entry)
            }
            .alert(tr("Проверьте цель"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { problem = tr("Введите название."); return }
        guard let target = Money.parse(targetText), target > 0 else { problem = tr("Введите сумму цели больше нуля."); return }
        let saved = savedText.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : Money.parse(savedText)
        guard let saved else { problem = tr("«Уже есть» введено неверно."); return }
        var goal = draft
        goal.name = name
        goal.target = target
        goal.saved = saved
        // The picker shows today until it is touched.
        goal.desiredDate = hasDate ? goal.desiredDate ?? .now : nil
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
    @State private var search = ""
    /// The month as a calendar of debts instead of the list.
    @State private var showingCalendar = false
    @State private var month = Period(mode: .month)
    @State private var selectedDay: Date?
    @State private var showingAllDue = false

    var body: some View {
        let book = store.book
        let found = book.debts(matching: search)
        // Without debts there is no button back to the list.
        let calendarShown = showingCalendar && !book.debts.isEmpty
        ScrollViewReader { list in
            List {
                if book.debts.isEmpty {
                    ListSection {
                        EmptyHint(title: tr("Долгов нет"), message: tr("Отмечайте, кому дали в долг и у кого взяли. Возвраты уменьшают остаток."),
                                  icon: "person.2.fill", actionTitle: tr("Новый долг")) { Entitlements.shared.attempt(.debts, in: book, paywall: { paywall = $0 }) { adding = true } }
                    }
                    .cardRows()
                }
                if !book.debts.isEmpty {
                    ListSection { ListSearchField(prompt: tr("Поиск по долгам"), text: $search) }
                    if calendarShown {
                        calendarSections(found, book: book, list: list)
                    } else if found.isEmpty {
                        ListSection {
                            EmptyHint(title: tr("Ничего не найдено"), message: tr("Нет долгов с таким именем или заметкой."), icon: "magnifyingglass")
                        }
                        .cardRows()
                    } else {
                        listSections(found, book: book)
                    }
                }
            }
            .appListStyle()
        }
        .pullToAdd { Entitlements.shared.attempt(.debts, in: store.book, paywall: { paywall = $0 }) { adding = true } }
        .navigationTitle(tr("Долги"))
        .inlineTitle()
        .appDialog(item: $deleting, title: { tr("Удалить долг «\($0.person)»?") }, message: { _ in tr("Уже сделанные записи останутся.") },
                   choices: { debt in [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(debt: debt.id) }] })
        .toolbar {
            if !book.debts.isEmpty {
                ToolbarItem(placement: .automatic) { CalendarButton(shown: $showingCalendar) }
            }
            ToolbarItem(placement: .primaryAction) { Button { Entitlements.shared.attempt(.debts, in: book, paywall: { paywall = $0 }) { adding = true } } label: { Label("Новый долг", systemImage: "plus") } }
        }
        .onChange(of: showingCalendar) {
            month = Period(mode: .month)
            selectedDay = nil
            showingAllDue = false
        }
        .entryPanel(isPresented: $adding, height: 720) { DebtScreen(debt: nil).appAppearance() }
        .paywall($paywall)
    }

    /// The month, then the chosen day, or the nearest days to pay back and what happened in the month.
    @ViewBuilder private func calendarSections(_ found: [Debt], book: Book, list: ScrollViewProxy) -> some View {
        let all = book.events(of: found, in: month.range)
        // The chosen day may have nothing left after a search or a change.
        let ofDay = all.filter { $0.date.startOfDay == selectedDay }
        ListSection { DebtsCalendar(month: $month, events: all, selected: $selectedDay).id(Self.calendarID) }.cardRows()
        if ofDay.isEmpty {
            let due = book.dueEvents(of: found)
            if !due.isEmpty { dueSection(due, book: book, list: list) }
            let happened = all.filter { $0.kind != .due }
            if !happened.isEmpty {
                ListSection(tr("Что было")) { eventRows(happened, book: book) }.cardRows()
            } else if due.isEmpty {
                ListSection { Text("В этом месяце по долгам ничего нет").foregroundStyle(Palette.note) }.cardRows()
            }
        } else {
            ListSection { eventRows(ofDay, book: book) }.cardRows()
        }
    }

    private static let calendarID = "calendar"
    /// How many of the nearest days are shown before «Показать все».
    private static let dueShown = 3

    /// A tap turns the calendar to the day.
    private func dueSection(_ due: [DebtEvent], book: Book, list: ScrollViewProxy) -> some View {
        ListSection(tr("Ближайшие сроки")) {
            ForEach(showingAllDue ? due : Array(due.prefix(Self.dueShown))) { event in
                Button {
                    month = Period(mode: .month, anchor: event.date)
                    selectedDay = event.date.startOfDay
                    withAnimation { list.scrollTo(Self.calendarID, anchor: .center) }
                } label: {
                    DebtDueRow(event: event, book: book)
                }
                .buttonStyle(.plain)
                .deleteSwipe { deleting = event.debt }
            }
            if !showingAllDue, due.count > Self.dueShown {
                Button("Показать все: \(due.count)") { showingAllDue = true }
            }
        }
        .cardRows()
    }

    private func eventRows(_ events: [DebtEvent], book: Book) -> some View {
        ForEach(events) { event in
            NavigationLink { DebtDetailView(debtID: event.debt.id) } label: { DebtEventRow(event: event, book: book) }
                .deleteSwipe { deleting = event.debt }
        }
    }

    @ViewBuilder private func listSections(_ found: [Debt], book: Book) -> some View {
        ForEach(DebtDirection.allCases) { direction in
            let active = found.filter { $0.direction == direction && $0.state == .active }
            if !active.isEmpty {
                ListSection {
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
        let closed = found.filter { $0.state != .active }
        if !closed.isEmpty {
            ListSection(tr("Закрытые")) {
                ForEach(closed) { debt in
                    NavigationLink { DebtDetailView(debtID: debt.id) } label: { DebtRow(debt: debt, book: book) }
                        .deleteSwipe { deleting = debt }
                }
            }
            .cardRows()
        }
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
                .foregroundStyle(overdue ? Palette.expense : Palette.note)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(Money.format(book.remaining(debt), currency)).fontWeight(.semibold).monospacedDigit()
                Text("из \(Money.format(debt.amount, currency))").font(.app(.caption)).foregroundStyle(Palette.note)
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
                ListSection {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(debt.direction == .lent ? "\(debt.person) должен вам" : "Вы должны: \(debt.person)")
                            .font(.app(.subheadline).weight(.semibold)).foregroundStyle(Palette.note)
                        HeroAmount(caption: tr("Осталось"), amount: book.remaining(debt), currency: currency)
                        ProgressBar(value: debt.amount > 0 ? Double(book.repaid(debt)) / Double(debt.amount) : 0, warnAt: 2, tint: Palette.income)
                        AmountLine(title: tr("Сумма долга"), amount: Money.double(debt.amount))
                        AmountLine(title: tr("Возвращено"), amount: Money.double(book.repaid(debt)), tint: Palette.income)
                        if let due = debt.dueDate { HStack { Text("Срок").foregroundStyle(Palette.note); Spacer(); Text(due.shortDate) } }
                        if debt.state != .active, let date = debt.settledAt {
                            AmountLineText(title: debt.state == .forgiven ? tr("Прощён") : tr("Закрыт"), value: date.shortDate)
                        }
                        if !debt.note.isEmpty { Text(debt.note).foregroundStyle(Palette.note) }
                    }
                }
                .cardRows()
                if debt.state == .active {
                    ListSection {
                        Button { repaying = true } label: { Label(debt.direction == .lent ? "Получить часть долга" : "Вернуть часть долга", systemImage: "arrow.uturn.backward.circle") }
                        if debt.direction == .lent {
                            Button { confirming = .forgive } label: { Label("Простить долг", systemImage: "heart") }
                        }
                        Button { confirming = .close } label: { Label("Закрыть долг", systemImage: "checkmark.seal") }
                    }
                    .cardRows()
                } else {
                    ListSection {
                        Button { store.setState(.active, debt: debt.id) } label: { Label("Открыть снова", systemImage: "arrow.counterclockwise") }
                    }
                    .cardRows()
                }
                ListSection(tr("Возвраты")) {
                    let repayments = book.repayments(of: debt)
                    if repayments.isEmpty { Text("Пока ничего не вернули").foregroundStyle(Palette.note) }
                    ForEach(repayments) { record in
                        Button { router.edit(record) } label: { RecordRow(record: record, book: book) }.buttonStyle(.plain)
                    }
                }
                .cardRows()
                ListSection {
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
                case .close: tr("Закрыть долг?")
                case .forgive: tr("Простить долг?")
                case .delete: tr("Удалить долг?")
                }
            }, message: { action in
                switch action {
                case .close: tr("Долг уйдёт в закрытые. Баланс не изменится.")
                case .forgive: tr("Остаток не вернётся, баланс счёта не изменится. Долг уйдёт в закрытые.")
                case .delete: tr("Долг исчезнет из списка. Записи о выдаче и возвратах останутся обычными записями.")
                }
            }) { action in
                switch action {
                case .close: [DialogChoice(title: tr("Закрыть"), icon: "checkmark.seal", kind: .primary) { store.setState(.closed, debt: debt.id) }]
                case .forgive: [DialogChoice(title: tr("Простить"), icon: "heart", kind: .primary) { store.setState(.forgiven, debt: debt.id) }]
                case .delete: [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(debt: debt.id); dismiss() }]
                }
            }
        } else {
            EmptyHint(title: tr("Долг удалён"), message: "", icon: "trash")
        }
    }
}

struct DebtForm: View {
    let debt: Debt?
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var leaving = LeaveQuestion()
    @State private var draft = Debt(direction: .lent, person: "", accountID: UUID(), amount: 0, date: .now)
    @State private var amountText = ""
    @State private var hasDue = false
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var problem: String?

    private var entry: [AnyHashable] { [draft, Money.parse(amountText) ?? 0, hasDue] }

    var body: some View {
        let book = store.book
        FormChrome {
            Form {
                ListSection {
                    SegmentedChoice(tr("Направление"), selection: $draft.direction, options: DebtDirection.allCases.map { ($0, $0.verb) })
                    .disabled(debt != nil)
                    TextField(draft.direction == .lent ? "Кому" : "У кого", text: $draft.person)
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.person.isEmpty)
                    AmountInput(title: tr("Сумма"), text: $amountText, tint: draft.direction == .lent ? Palette.loan : Palette.balance,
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
            .formChrome(debt == nil ? tr("Новый долг") : tr("Долг")) {
                Button("Отмена") { leaving.cancel(entry) { close() } }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .leaveGuard($leaving, entry: entry, isNew: debt == nil) { close() }
            .onFirstAppear {
                if let debt {
                    draft = debt
                    amountText = Money.editable(debt.amount)
                    hasDue = debt.dueDate != nil
                } else if let first = book.sortedAccounts().first {
                    draft.accountID = first.id
                }
                leaving.open(with: entry)
            }
            .alert(tr("Проверьте долг"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private func save() {
        let person = draft.person.trimmingCharacters(in: .whitespaces)
        guard !person.isEmpty else { problem = tr("Укажите, кто должен или кому."); return }
        guard let amount = Money.parse(amountText), amount > 0 else { problem = tr("Введите сумму больше нуля."); return }
        guard store.book.account(draft.accountID) != nil else { problem = tr("Выберите счёт."); return }
        var debt = draft
        debt.person = person
        debt.amount = amount
        // The picker shows today until it is touched.
        debt.dueDate = hasDue ? debt.dueDate ?? .now : nil
        store.save(debt)
        close()
    }
}

struct RepaymentForm: View {
    let debt: Debt
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var leaving = LeaveQuestion()
    @State private var amountText = ""
    @State private var accountID = UUID()
    @State private var date = Date.now
    @State private var keypadShown = true

    private var entry: [AnyHashable] { [Money.parse(amountText) ?? 0] }

    var body: some View {
        let book = store.book
        FormChrome {
            Form {
                ListSection {
                    AmountInput(title: debt.direction == .lent ? tr("Сколько получили") : tr("Сколько вернули"), text: $amountText, tint: Book.repaymentType(debt.direction).tint,
                                currency: book.currency(of: accountID), keypadShown: $keypadShown)
                    Picker(debt.direction == .lent ? "На счёт" : "Со счёта", selection: $accountID) {
                        ForEach(book.sortedAccounts()) { Text($0.name).tag($0.id) }
                    }
                    DatePicker("Дата", selection: $date)
                } footer: {
                    let left = Money.format(book.remaining(debt), book.currency(of: debt.accountID))
                    Text((debt.direction == .lent ? tr("Осталось получить: \(left).") : tr("Осталось вернуть: \(left).")) + " "
                         + tr("Часть можно вносить сколько угодно раз, каждый раз с нужного счёта."))
                }
                .cardRows()
                ListSection {
                    Button(debt.direction == .lent ? "Получили всё" : "Вернули всё") {
                        amountText = Money.editable(book.convert(book.remaining(debt), from: book.currency(of: debt.accountID), to: book.currency(of: accountID)))
                    }
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(debt.direction == .lent ? tr("Получение долга") : tr("Возврат долга")) {
                Button("Отмена") { leaving.cancel(entry) { close() } }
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
            .leaveGuard($leaving, entry: entry, isNew: true) { close() }
            .onAppear {
                accountID = debt.accountID
                leaving.open(with: entry)
            }
            // The amount is in the currency of the account: another one gets it converted.
            .onChange(of: accountID) { old, new in
                guard book.account(old) != nil, let amount = Money.parse(amountText) else { return }
                amountText = Money.editable(book.convert(amount, from: book.currency(of: old), to: book.currency(of: new)))
            }
        }
    }
}
