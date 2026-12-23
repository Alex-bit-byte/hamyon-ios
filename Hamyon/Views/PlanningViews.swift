import SwiftUI
import UniformTypeIdentifiers

struct LoanRef: Hashable { let id: UUID }
struct DebtRef: Hashable { let id: UUID }
struct PaymentRef: Hashable { let id: UUID }

enum PlanningSection: String, Hashable, CaseIterable {
    case budgets, planned, goals, debts, loans, shopping
}

/// The planning hub: tiles for budgets, planned payments, goals and debts, each with its headline number.
struct PlanningView: View {
    @Environment(Store.self) private var store
    private let settings = AppSettings.shared
    @State private var dragged: PlanningSection?

    private var book: Book { store.book }

    /// The tiles in the order the user chose; sections that are not in the saved order go last.
    private var sections: [PlanningSection] {
        let saved = settings.planningOrder.compactMap(PlanningSection.init(rawValue:))
        var result: [PlanningSection] = []
        for section in saved + PlanningSection.allCases where !result.contains(section) { result.append(section) }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: settings.planningAsList ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 160), spacing: 12)], spacing: 12) {
                    ForEach(sections, id: \.self) { section in tile(section) }
                }
                .animation(.default, value: sections)
                .animation(.default, value: settings.planningAsList)
                if !book.budgets.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Бюджеты сейчас").headingFont()
                        ForEach(book.budgets) { budget in
                            NavigationLink(value: budget.id) {
                                BudgetSummary(budget: budget, status: book.status(of: budget), currency: book.baseCurrency, categories: book.budgetCategories(budget))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .card()
                    BudgetTotals(budgets: book.budgets)
                }
            }
            .padding(16)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .screenTitle("Планы")
        .toolbar {
            ToolbarItemGroup(placement: toolbarPlacement) {
                Button { settings.planningAsList.toggle() } label: {
                    Image(systemName: settings.planningAsList ? "square.grid.2x2" : "line.3.horizontal")
                }
                .accessibilityLabel(settings.planningAsList ? "Показать плитками" : "Показать списком")
                NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Настройки")
            }
        }
        .navigationDestination(for: PlanningSection.self) { section in
            switch section {
            case .budgets: BudgetsView()
            case .planned: PlannedPaymentsView()
            case .goals: GoalsView()
            case .debts: DebtsView()
            case .loans: LoansView()
            case .shopping: ShoppingView()
            }
        }
        .navigationDestination(for: UUID.self) { BudgetDetailView(budgetID: $0) }
        .navigationDestination(for: LoanRef.self) { LoanDetailView(loanID: $0.id) }
        .navigationDestination(for: DebtRef.self) { DebtDetailView(debtID: $0.id) }
        .navigationDestination(for: PaymentRef.self) { PaymentConfirmView(paymentID: $0.id) }
        .navigationDestination(for: ShoppingRef.self) { ShoppingListView(listID: $0.id) }
    }

    private var toolbarPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }

    /// A tile or a row; it opens on a tap and is picked up with a long press, like an icon on the home screen.
    private func tile(_ section: PlanningSection) -> some View {
        NavigationLink(value: section) { tileContent(section) }
            .buttonStyle(.plain)
            .onDrag {
                dragged = section
                return NSItemProvider(object: section.rawValue as NSString)
            }
            .onDrop(of: [.text], delegate: TileDropDelegate(target: section, sections: sections, dragged: $dragged) { order in
                settings.planningOrder = order.map(\.rawValue)
            })
            .accessibilityHint("Удерживайте и перетащите, чтобы поменять порядок")
    }

    private func info(_ section: PlanningSection) -> (title: String, subtitle: String, icon: String, tint: Color) {
        switch section {
        case .budgets: ("Бюджеты", budgetsLine, "gauge.with.dots.needle.33percent", Palette.accent)
        case .planned: ("Платежи", plannedLine, "calendar", Palette.balance)
        case .goals: ("Цели", goalsLine, "flag.fill", Palette.savingsButton)
        case .debts: ("Долги", debtsLine, "arrow.left.arrow.right", Palette.loan)
        case .loans: ("Кредиты", loansLine, "percent", Palette.expense)
        case .shopping: ("Список покупок", shoppingTileLine(book), "cart.fill", listTintColor)
        }
    }

    @ViewBuilder
    private func tileContent(_ section: PlanningSection) -> some View {
        let item = info(section)
        if settings.planningAsList {
            HStack(spacing: 14) {
                IconBadge(icon: item.icon, tint: item.tint, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.app(.headline))
                    Text(item.subtitle).font(.app(.footnote)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.app(.footnote).weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 2)
            .card()
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        } else {
            SettingsTile(title: item.title, subtitle: item.subtitle, icon: item.icon, tint: item.tint)
        }
    }

    private var listTintColor: Color { Color(red: 0x2F / 255, green: 0xB5 / 255, blue: 0xB0 / 255) }

    private var budgetsLine: String {
        let over = book.budgets.filter { book.status(of: $0).remaining < 0 }.count
        if book.budgets.isEmpty { return "Лимиты трат на неделю, месяц или год" }
        return over > 0 ? "Превышено: \(over) из \(book.budgets.count)" : "Все в норме: \(book.budgets.count)"
    }

    private var plannedLine: String {
        guard let next = book.planned.compactMap({ book.nextDate(of: $0) }).min() else { return "Аренда, связь, зарплата по графику" }
        return next < Date.now.startOfDay ? "Просрочен: \(next.dayTitle.lowercased())" : "Ближайший: \(next.dayTitle.lowercased())"
    }

    private var goalsLine: String {
        let active = book.goals.filter { $0.state == .active }
        if active.isEmpty { return "Копите на что-то важное" }
        let saved = active.reduce(Minor(0)) { $0 + $1.saved }
        return "Накоплено \(Money.format(saved, book.baseCurrency))"
    }

    private var loansLine: String {
        let active = book.allLoans.filter { book.summary(of: $0).remaining > 0 }
        if active.isEmpty { return "Платёж по ставке, график и напоминания" }
        let left = active.reduce(Minor(0)) { $0 + book.toBase(book.summary(of: $1).remaining, book.currency(of: $1.accountID)) }
        return "Осталось \(Money.format(left, book.baseCurrency))"
    }

    private var debtsLine: String {
        let active = book.debts.filter { $0.state == .active }
        if active.isEmpty { return "Кто кому и сколько должен" }
        return "Открытых: \(active.count)"
    }
}

/// Moves the dragged tile to the place of the tile it is held over.
private struct TileDropDelegate: DropDelegate {
    let target: PlanningSection
    let sections: [PlanningSection]
    @Binding var dragged: PlanningSection?
    let save: ([PlanningSection]) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragged, dragged != target,
              let from = sections.firstIndex(of: dragged), let to = sections.firstIndex(of: target) else { return }
        var order = sections
        order.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        save(order)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragged = nil
        return true
    }
}

// MARK: - Budgets

struct BudgetSummary: View {
    let budget: Budget
    let status: BudgetStatus
    let currency: String
    /// The categories the money is set aside for, shown as icons.
    var categories: [Category] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if categories.isEmpty {
                    // No categories chosen: the budget takes every expense.
                    IconBadge(icon: "square.grid.2x2.fill", tint: AppColors.color(budget.color), size: 28)
                } else {
                    HStack(spacing: -6) {
                        ForEach(categories.prefix(4)) { category in
                            IconBadge(icon: category.icon, tint: AppColors.color(category.color), size: 28, filled: true)
                                .overlay { Circle().strokeBorder(Color.cardBackground, lineWidth: 2) }
                        }
                    }
                    if categories.count > 4 {
                        Text("+\(categories.count - 4)").font(.app(.caption).weight(.semibold)).foregroundStyle(.secondary)
                    }
                }
                Text(budget.name).font(.rowTitle).lineLimit(1)
                Spacer()
                Text(budget.period.title).font(.app(.caption).weight(.semibold)).foregroundStyle(.secondary)
            }
            ProgressBar(value: status.progress, warnAt: Double(budget.alertPercent) / 100)
            HStack {
                Text("\(Money.format(status.spent, currency)) из \(Money.format(status.limit, currency))")
                    .font(.app(.footnote)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if status.planned > 0, status.freeAfterPlanned >= 0 {
                    Text("Свободно \(Money.format(status.freeAfterPlanned, currency)) после плановых")
                        .font(.app(.footnote).weight(.semibold)).monospacedDigit()
                } else if status.remaining >= 0 {
                    Text("Осталось \(Money.format(status.remaining, currency))").font(.app(.footnote).weight(.semibold)).monospacedDigit()
                } else {
                    Text("Перерасход \(Money.format(-status.remaining, currency))")
                        .font(.app(.footnote).weight(.semibold)).foregroundStyle(Palette.expense).monospacedDigit()
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct BudgetsView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var advising = false
    @State private var paywall: PlusFeature?
    @State private var deleting: Budget?

    var body: some View {
        let book = store.book
        List {
            Section {
                Button {
                    if Entitlements.shared.isPlus { advising = true } else { paywall = .smartBudget }
                } label: {
                    HStack(spacing: 12) {
                        IconBadge(icon: "wand.and.stars", tint: Palette.accent, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Бюджет по моим тратам").font(.app(.headline)).foregroundStyle(.primary)
                            Text("Лимиты по расходам за последние месяцы").font(.app(.caption)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: Entitlements.shared.isPlus ? "chevron.right" : "lock.fill")
                            .font(.app(.footnote).weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .cardRows()
            if book.budgets.isEmpty {
                Section {
                    EmptyHint(title: "Бюджетов нет", message: "Бюджет — это лимит трат по категориям, счетам или меткам на неделю, месяц, год или свои даты.",
                              icon: "gauge.with.dots.needle.33percent", actionTitle: "Создать бюджет") { Entitlements.shared.attempt(.budgets, in: book, paywall: { paywall = $0 }) { adding = true } }
                }
                .cardRows()
            }
            ForEach(book.budgets) { budget in
                Section {
                    NavigationLink(value: budget.id) {
                        BudgetSummary(budget: budget, status: book.status(of: budget), currency: book.baseCurrency, categories: book.budgetCategories(budget))
                    }
                    .deleteSwipe { deleting = budget }
                }
                .cardRows()
            }
        }
        .appListStyle()
        #if os(iOS)
        // The cards of the budgets sit close together.
        .listSectionSpacing(6)
        #endif
        .pullToAdd { Entitlements.shared.attempt(.budgets, in: store.book, paywall: { paywall = $0 }) { adding = true } }
        .navigationTitle("Бюджеты")
        .inlineTitle()
        .appDialog(item: $deleting, title: { "Удалить бюджет «\($0.name)»?" }, message: { _ in "Записи останутся." },
                   choices: { budget in [DialogChoice(title: "Удалить", icon: "trash") { store.delete(budget: budget.id) }] })
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Entitlements.shared.attempt(.budgets, in: book, paywall: { paywall = $0 }) { adding = true } } label: { Label("Новый бюджет", systemImage: "plus") }
            }
        }
        .entryPanel(isPresented: $adding, height: 760) { BudgetScreen(budget: nil).appAppearance() }
        .entryPanel(isPresented: $advising, height: 760) { SmartBudgetView().appAppearance() }
        .paywall($paywall)
    }
}

struct BudgetDetailView: View {
    let budgetID: UUID
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var anchor = Date.now

    var body: some View {
        let book = store.book
        if let budget = book.budgets.first(where: { $0.id == budgetID }) {
            let status = book.status(of: budget, at: anchor)
            let records = book.records(of: budget, in: status.range)
            List {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        if budget.period != .once {
                            HStack {
                                CircleIconButton(icon: "chevron.left", label: "Предыдущий период") { shift(budget, -1) }
                                Spacer()
                                Text(rangeTitle(status.range)).font(.app(.headline))
                                Spacer()
                                let atNow = status.range.contains(.now)
                                CircleIconButton(icon: "chevron.right", label: "Следующий период") { shift(budget, 1) }
                                    .disabled(atNow).opacity(atNow ? 0.3 : 1)
                            }
                        } else {
                            Text(rangeTitle(status.range)).font(.app(.headline))
                        }
                        // The plain answer first: what can still be spent once the planned payments are paid.
                        HeroAmount(caption: status.freeAfterPlanned >= 0 ? "Свободно после плановых платежей" : "Не хватит на плановые платежи",
                                   amount: abs(status.freeAfterPlanned), currency: book.baseCurrency)
                        ProgressBar(value: status.limit > 0 ? Double(status.spent + status.planned) / Double(status.limit) : 0,
                                    warnAt: Double(budget.alertPercent) / 100)
                        AmountLine(title: "Лимит", amount: Money.double(status.limit))
                        AmountLine(title: "Потрачено", amount: Money.double(status.spent), tint: Palette.expense)
                        AmountLine(title: "Плановые платежи до конца", amount: Money.double(status.planned), tint: Palette.loan)
                        AmountLine(title: status.remaining >= 0 ? "Осталось без учёта плановых" : "Перерасход",
                                   amount: Money.double(abs(status.remaining)))
                    }
                }
                .cardRows()
                if status.range.contains(.now) {
                    Section {
                        AmountLine(title: "Обычные траты до конца, в среднем", amount: Money.double(status.usual))
                        AmountLine(title: "Ожидается всего", amount: Money.double(status.predicted), tint: Palette.loan)
                        AmountLine(title: "Ожидаемый остаток", amount: Money.double(status.expectedBalance),
                                   tint: status.expectedBalance >= 0 ? Palette.income : Palette.expense)
                    } header: {
                        Text("Прогноз по средним тратам")
                    } footer: {
                        Text("Это оценка, а не план: среднее за три прошлых периода без плановых платежей, на оставшиеся дни. Точная цифра — «Свободно после плановых» выше.")
                    }
                    .cardRows()
                }
                Section("Записи") {
                    if records.isEmpty { Text("В этом периоде трат по бюджету нет").foregroundStyle(.secondary) }
                    ForEach(records) { record in
                        Button { router.open(record, in: book) } label: { RecordRow(record: record, book: book) }.buttonStyle(.plain)
                    }
                }
                .cardRows()
            }
            .appListStyle()
            .navigationTitle(budget.name)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .automatic) { Button { editing = true } label: { Label("Изменить", systemImage: "pencil") } }
            }
            .entryPanel(isPresented: $editing, height: 760) { BudgetScreen(budget: budget, onDelete: { dismiss() }).appAppearance() }
        } else {
            EmptyHint(title: "Бюджет удалён", message: "", icon: "trash")
        }
    }

    private func shift(_ budget: Budget, _ step: Int) {
        let component: Calendar.Component = budget.period == .week ? .weekOfYear : (budget.period == .month ? .month : .year)
        anchor = AppCalendar.current.date(byAdding: component, value: step, to: anchor) ?? anchor
    }

    private func rangeTitle(_ range: DateRange) -> String {
        let last = AppCalendar.current.date(byAdding: .day, value: -1, to: range.end) ?? range.end
        // Day and month fit the bar; the year only when the range is not this year.
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU"))
        if !AppCalendar.current.isDate(last, equalTo: .now, toGranularity: .year) { style = style.year() }
        return "\(range.start.formatted(style)) – \(last.formatted(style))"
    }
}

struct BudgetForm: View {
    let budget: Budget?
    var onDelete: () -> Void = {}
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = Budget(name: "", amount: 0)
    @State private var amountText = ""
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
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Еда и кафе»"))
                        .accessibilityLabel("Название")
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.name.isEmpty)
                    AmountInput(title: "Лимит", text: $amountText, tint: Palette.accent, currency: book.baseCurrency, keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
                    Picker("Период", selection: $draft.period) {
                        ForEach(BudgetPeriod.allCases) { Text($0.title).tag($0) }
                    }
                    if draft.period == .once {
                        DatePicker("С", selection: Binding(get: { draft.start ?? .now }, set: { draft.start = $0 }), displayedComponents: .date)
                        DatePicker("По", selection: Binding(get: { draft.end ?? .now }, set: { draft.end = $0 }), displayedComponents: .date)
                    }
                    Stepper("Предупредить с \(draft.alertPercent) %", value: $draft.alertPercent, in: 10...100, step: 5)
                    if draft.period == .month,
                       let typical = book.typicalSpending(categoryIDs: draft.categoryIDs, accountIDs: draft.accountIDs, labelIDs: draft.labelIDs) {
                        HStack {
                            Label("Обычно около \(Money.format(typical, book.baseCurrency)) в месяц", systemImage: "lightbulb")
                                .font(.app(.subheadline)).foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                            Button("Подставить") { amountText = Money.editable(BudgetAdvice.roundedUp(typical)) }
                                .font(.app(.subheadline).weight(.semibold))
                                .buttonStyle(.plain)
                                .foregroundStyle(Palette.accent)
                        }
                    }
                }
                .cardRows()
                Section {
                    ForEach(book.topCategories(.expense)) { category in
                        categoryRow(category, indented: false)
                        // Subcategories open under a category once it, or one of them, is chosen.
                        let children = book.children(of: category.id)
                        if draft.categoryIDs.contains(category.id) || children.contains(where: { draft.categoryIDs.contains($0.id) }) {
                            ForEach(children) { child in
                                categoryRow(child, indented: true)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    }
                } header: {
                    Text("Категории")
                } footer: {
                    Text("Ничего не выбрано — в бюджет идут все расходы. Можно отметить несколько категорий. Отмеченная категория считается со всеми подкатегориями; чтобы считать только часть, отметьте нужные подкатегории.")
                }
                .cardRows()
                Section {
                    ForEach(book.sortedAccounts()) { account in
                        checkRow(account.name, icon: account.kind.icon, tint: AppColors.color(account.color), on: draft.accountIDs.contains(account.id)) {
                            toggle(&draft.accountIDs, account.id)
                        }
                    }
                } header: {
                    Text("Счета")
                } footer: {
                    Text("Ничего не выбрано — учитываются все счета.")
                }
                .cardRows()
                if !book.labels.isEmpty {
                    Section("Метки") {
                        ForEach(book.labels) { label in
                            checkRow(label.name, icon: "tag.fill", tint: AppColors.color(label.color), on: draft.labelIDs.contains(label.id)) {
                                toggle(&draft.labelIDs, label.id)
                            }
                        }
                    }
                    .cardRows()
                }
                Section("Цвет") { ColorChoice(selection: $draft.color) }.cardRows()
                if let budget {
                    Section {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Удалить бюджет", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                    }
                    .cardRows()
                    .appDialog(isPresented: $confirmingDelete, title: "Удалить бюджет «\(budget.name)»?", message: "Записи останутся.",
                               choices: [DialogChoice(title: "Удалить", icon: "trash") { store.delete(budget: budget.id); close(); onDelete() }])
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(budget == nil ? "Новый бюджет" : "Бюджет") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .onAppear {
                if let budget { draft = budget; amountText = Money.editable(budget.amount) } else { draft.color = book.budgets.count }
            }
            .alert("Проверьте бюджет", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("Понятно", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private func categoryRow(_ category: Category, indented: Bool) -> some View {
        checkRow(category.name, icon: category.icon, tint: AppColors.color(category.color),
                 on: book.isChosen(category, in: draft.categoryIDs), indented: indented) {
            withAnimation(.easeOut(duration: 0.2)) {
                draft.categoryIDs = book.toggling(category.id, in: draft.categoryIDs)
            }
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { problem = "Введите название."; return }
        guard let amount = Money.parse(amountText), amount > 0 else { problem = "Введите лимит больше нуля."; return }
        if draft.period == .once, (draft.end ?? .now) < (draft.start ?? .now) { problem = "Дата окончания раньше начала."; return }
        var budget = draft
        budget.name = name
        budget.amount = amount
        if budget.period == .once { budget.start = budget.start ?? .now; budget.end = budget.end ?? .now }
        store.save(budget)
        close()
    }
}

func toggle(_ list: inout [UUID], _ id: UUID) {
    if let index = list.firstIndex(of: id) { list.remove(at: index) } else { list.append(id) }
}

func checkRow(_ title: String, icon: String, tint: Color, on: Bool, indented: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 12) {
            IconBadge(icon: icon, tint: tint, size: indented ? 24 : 28)
            Text(title).foregroundStyle(.primary).font(indented ? .app(.subheadline) : .app(.body))
            Spacer()
            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Palette.accent : Color.secondary)
        }
        .padding(.leading, indented ? 28 : 0)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(on ? .isSelected : [])
}

// MARK: - Planned payments

struct PlannedRow: View {
    let payment: PlannedPayment
    let date: Date
    let book: Book

    var body: some View {
        let category = book.category(payment.categoryID)
        let overdue = date < Date.now.startOfDay
        HStack(spacing: 12) {
            IconBadge(icon: payment.type == .transfer ? "arrow.left.arrow.right" : (category?.icon ?? "calendar"),
                      tint: category.map { AppColors.color($0.color) } ?? Palette.balance, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(payment.name).font(.rowTitle).lineLimit(1)
                Text("\(date.dayTitle) · \(payment.autoConfirm ? "автоматически" : "по подтверждению")")
                    .font(.rowDetail)
                    .foregroundStyle(overdue ? Palette.expense : .secondary)
            }
            Spacer()
            MoneyText(amount: payment.amount, currency: book.currency(of: payment.accountID), type: payment.type)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct DuePaymentRow: View {
    let payment: PlannedPayment
    @Environment(Store.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let date = store.book.nextDate(of: payment) {
                PlannedRow(payment: payment, date: date, book: store.book)
            }
            HStack(spacing: 10) {
                Button { store.confirm(planned: payment.id) } label: {
                    Label("Записать", systemImage: "checkmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accentStrong)
                Button { store.skip(planned: payment.id) } label: {
                    Label("Пропустить", systemImage: "forward.end").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// A loan payment that has come due: one tap records it.
struct DueLoanRow: View {
    let loan: Loan
    let installment: LoanInstallment
    @Environment(Store.self) private var store

    var body: some View {
        let book = store.book
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconBadge(icon: "percent", tint: AppColors.color(loan.color), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Кредит: \(loan.name)").font(.rowTitle).lineLimit(1)
                    Text("\(installment.date.dayTitle) · по графику").font(.app(.footnote)).foregroundStyle(Palette.expense)
                }
                Spacer()
                Text(Money.format(-installment.payment, book.currency(of: loan.accountID))).fontWeight(.semibold).foregroundStyle(Palette.expense).monospacedDigit()
            }
            Button { store.payNextInstallment(of: loan.id) } label: {
                Label("Записать платёж", systemImage: "checkmark").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accentStrong)
        }
    }
}

/// Where a payment reminder leads: the payment with "Записать" and "Пропустить".
struct PaymentConfirmView: View {
    let paymentID: UUID
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var editing: PlannedEditorRequest?
    /// What was done a moment ago ("Записано"), shown before going back to the notifications.
    @State private var done: String?

    private func finish(_ text: String) {
        done = text
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            router.openNotifications()
        }
    }

    var body: some View {
        let book = store.book
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let done {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").font(.app(size: 44)).foregroundStyle(Palette.income)
                        Text(done).font(.app(.headline))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 30)
                    .card()
                } else if let payment = book.planned.first(where: { $0.id == paymentID }), let date = book.nextDate(of: payment) {
                    VStack(alignment: .leading, spacing: 14) {
                        PlannedRow(payment: payment, date: date, book: book)
                        Text(payment.autoConfirm
                             ? "Платёж запишется сам в день оплаты. Можно записать сейчас или пропустить этот раз."
                             : "Запишите платёж, когда он оплачен, или пропустите этот раз.")
                            .font(.app(.footnote)).foregroundStyle(.secondary)
                        Button { store.confirm(planned: payment.id); finish("Записано") } label: {
                            Label("Записать", systemImage: "checkmark").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accentStrong)
                        Button { store.skip(planned: payment.id); finish("Пропущено") } label: {
                            Label("Пропустить", systemImage: "forward.end").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        Button { editing = PlannedEditorRequest(payment: payment) } label: {
                            Label("Изменить платёж", systemImage: "pencil").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.accent)
                    }
                    .card()
                } else {
                    EmptyHint(title: "Платёж уже обработан", message: "Он записан, пропущен или удалён.", icon: "checkmark.circle")
                        .card()
                }
            }
            .padding(16)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Платёж")
        .inlineTitle()
        .entryPanel(item: $editing, height: 780) { PlannedScreen(payment: $0.payment).appAppearance() }
    }
}

struct PlannedPaymentsView: View {
    @Environment(Store.self) private var store
    @State private var editing: PlannedEditorRequest?
    @State private var paywall: PlusFeature?
    @State private var deleting: PlannedPayment?

    var body: some View {
        let book = store.book
        let active = book.planned.compactMap { payment in book.nextDate(of: payment).map { (payment, $0) } }.sorted { $0.1 < $1.1 }
        let finished = book.planned.filter { book.nextDate(of: $0) == nil }
        let dueIDs = Set(book.duePayments().map(\.id))
        List {
            if book.planned.isEmpty {
                Section {
                    EmptyHint(title: "Плановых платежей нет",
                              message: "Повторяющиеся траты и доходы по графику: приложение напомнит о них или запишет само.",
                              icon: "calendar.badge.plus", actionTitle: "Добавить платёж") { Entitlements.shared.attempt(.payments, in: book, paywall: { paywall = $0 }) { editing = PlannedEditorRequest(payment: nil) } }
                }
                .cardRows()
            }
            if !active.isEmpty {
                let monthEnd = Period(mode: .month).range
                let thisMonth = book.planned.reduce(Minor(0)) { sum, payment in
                    guard payment.type == .expense else { return sum }
                    let count = book.occurrences(of: payment, in: DateRange(start: Date.now.startOfDay, end: monthEnd.end)).count
                    return sum + Minor(count) * book.toBase(payment.amount, book.currency(of: payment.accountID))
                }
                Section {
                    AmountLine(title: "Плановых трат до конца месяца", amount: Money.double(thisMonth), tint: Palette.expense)
                }
                .cardRows()
                Section("Предстоящие") {
                    ForEach(active, id: \.0.id) { payment, date in
                        VStack(alignment: .leading, spacing: 10) {
                            Button { editing = PlannedEditorRequest(payment: payment) } label: {
                                PlannedRow(payment: payment, date: date, book: book)
                            }
                            .buttonStyle(.plain)
                            if dueIDs.contains(payment.id) {
                                HStack(spacing: 10) {
                                    Button { store.confirm(planned: payment.id) } label: {
                                        Label("Записать", systemImage: "checkmark").frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(Palette.accentStrong)
                                    Button { store.skip(planned: payment.id) } label: {
                                        Label("Пропустить", systemImage: "forward.end").frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button { store.confirm(planned: payment.id) } label: { Label("Записать", systemImage: "checkmark") }
                                .tint(Palette.income)
                            Button { store.skip(planned: payment.id) } label: { Label("Пропустить", systemImage: "forward.end") }
                                .tint(Palette.loan)
                        }
                        .deleteSwipe { deleting = payment }
                        .contextMenu {
                            Button { store.confirm(planned: payment.id) } label: { Label("Записать сейчас", systemImage: "checkmark") }
                            Button { store.skip(planned: payment.id) } label: { Label("Пропустить этот раз", systemImage: "forward.end") }
                        }
                    }
                }
                .cardRows()
            }
            if !finished.isEmpty {
                Section("Завершённые") {
                    ForEach(finished) { payment in
                        Button { editing = PlannedEditorRequest(payment: payment) } label: {
                            HStack {
                                Text(payment.name).foregroundStyle(.secondary)
                                Spacer()
                                MoneyText(amount: payment.amount, currency: book.currency(of: payment.accountID), type: payment.type)
                            }
                        }
                        .buttonStyle(.plain)
                        .deleteSwipe { deleting = payment }
                    }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .pullToAdd { Entitlements.shared.attempt(.payments, in: store.book, paywall: { paywall = $0 }) { editing = PlannedEditorRequest(payment: nil) } }
        .navigationTitle("Плановые платежи")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Entitlements.shared.attempt(.payments, in: book, paywall: { paywall = $0 }) { editing = PlannedEditorRequest(payment: nil) } } label: { Label("Новый платёж", systemImage: "plus") }
            }
        }
        .appDialog(item: $deleting, title: { "Удалить «\($0.name)»?" }, message: { _ in "Уже сделанные записи останутся." },
                   choices: { payment in [DialogChoice(title: "Удалить", icon: "trash") { store.delete(planned: payment.id) }] })
        .entryPanel(item: $editing, height: 780) { PlannedScreen(payment: $0.payment).appAppearance() }
        .paywall($paywall)
    }
}

struct PlannedEditorRequest: Identifiable {
    let id = UUID()
    let payment: PlannedPayment?
}

struct PlannedForm: View {
    let payment: PlannedPayment?
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = PlannedPayment(name: "", amount: 0, accountID: UUID(), startDate: .now)
    @State private var amountText = ""
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var hasEnd = false
    @State private var confirmingDelete = false
    @State private var problem: String?

    private var book: Book { store.book }

    var body: some View {
        FormChrome {
            Form {
                Section {
                    Picker("Тип", selection: $draft.type) {
                        ForEach(RecordType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Аренда»"))
                        .accessibilityLabel("Название")
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.name.isEmpty)
                    AmountInput(title: "Сумма", text: $amountText, tint: draft.type.tint, currency: book.currency(of: draft.accountID), keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
                }
                .cardRows()
                Section {
                    Picker("Счёт", selection: $draft.accountID) {
                        ForEach(book.sortedAccounts()) { Text($0.name).tag($0.id) }
                    }
                    if draft.type == .transfer {
                        Picker("На счёт", selection: Binding(get: { draft.toAccountID }, set: { draft.toAccountID = $0 })) {
                            Text("Выберите").tag(UUID?.none)
                            ForEach(book.sortedAccounts().filter { $0.id != draft.accountID }) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    } else {
                        PickerLink {
                            CategoryPicker(kind: draft.type == .income ? .income : .expense, selection: $draft.categoryID)
                        } label: {
                            let category = book.category(draft.categoryID)
                            PickerRow(title: "Категория", value: category?.name ?? "Выберите", icon: category?.icon ?? "square.grid.2x2",
                                      tint: category.map { AppColors.color($0.color) } ?? Palette.accent)
                        }
                    }
                    TextField("Получатель", text: $draft.payee)
                }
                .cardRows()
                Section {
                    DatePicker("Первый платёж", selection: $draft.startDate, displayedComponents: .date)
                    Picker("Повтор", selection: $draft.repeatUnit) {
                        ForEach(RepeatUnit.allCases) { Text($0.title).tag($0) }
                    }
                    if draft.repeatUnit != .none {
                        Stepper("Каждые \(draft.repeatEvery) \(unitName)", value: $draft.repeatEvery, in: 1...36)
                        Toggle("Есть дата окончания", isOn: $hasEnd)
                        if hasEnd {
                            DatePicker("Последний платёж не позже", selection: Binding(get: { draft.endDate ?? .now }, set: { draft.endDate = $0 }),
                                       displayedComponents: .date)
                        }
                    }
                    Toggle("Записывать автоматически", isOn: $draft.autoConfirm)
                    Toggle("Напоминать о платеже", isOn: $draft.remind)
                    if draft.remind {
                        Toggle("Накануне", isOn: Binding(get: { draft.remindsDayBefore }, set: { draft.remindDayBefore = $0 }))
                        Toggle("В день платежа", isOn: Binding(get: { draft.remindsOnDay }, set: { draft.remindOnDay = $0 }))
                        DatePicker("Время", selection: Binding(
                            get: { AppCalendar.current.date(bySettingHour: draft.reminderMinutes / 60, minute: draft.reminderMinutes % 60, second: 0, of: .now) ?? .now },
                            set: { let c = AppCalendar.current.dateComponents([.hour, .minute], from: $0); draft.remindMinutes = (c.hour ?? 9) * 60 + (c.minute ?? 0) }
                        ), displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("График")
                } footer: {
                    Text(draft.autoConfirm
                         ? "В день платежа запись появится сама при открытии приложения."
                         : "В день платежа он появится в «Планах» с кнопками «Записать» и «Пропустить». Платёж на 31-е в коротком месяце приходится на последний день.")
                }
                .cardRows()
                Section {
                    TextField("Заметка", text: $draft.note, axis: .vertical)
                    PickerLink { LabelPicker(selection: $draft.labelIDs) } label: {
                        PickerRow(title: "Метки", value: draft.labelIDs.compactMap { book.label($0)?.name }.joined(separator: ", ").nilIfEmpty ?? "Нет", icon: "tag")
                    }
                }
                .cardRows()
                if let payment {
                    if let current = book.planned.first(where: { $0.id == payment.id }), let last = book.lastHandled(of: current) {
                        Section {
                            Button {
                                store.undoLast(planned: payment.id)
                                draft.handled = store.book.planned.first(where: { $0.id == payment.id })?.handled ?? draft.handled
                            } label: {
                                Label("\(last.record == nil ? "Отменить пропуск" : "Отменить запись") за \(last.date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "ru_RU"))))",
                                      systemImage: "arrow.uturn.backward")
                            }
                        } footer: {
                            Text("Платёж снова будет ждать подтверждения" + (last.record == nil ? "." : ", а запись удалится из списка.")
                                 + (current.autoConfirm ? " При автозаписи он запишется снова, если срок уже наступил: выключите её выше." : ""))
                        }
                        .cardRows()
                    }
                    Section {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Удалить платёж", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                    }
                    .cardRows()
                    .appDialog(isPresented: $confirmingDelete, title: "Удалить «\(payment.name)»?", message: "Уже сделанные записи останутся.",
                               choices: [DialogChoice(title: "Удалить", icon: "trash") { store.delete(planned: payment.id); close() }])
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(payment == nil ? "Новый платёж" : "Плановый платёж") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .onAppear {
                if let payment {
                    draft = payment
                    amountText = Money.editable(payment.amount)
                    hasEnd = payment.endDate != nil
                } else if let first = book.sortedAccounts().first {
                    draft.accountID = first.id
                }
            }
            .alert("Проверьте платёж", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("Понятно", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private var unitName: String {
        switch draft.repeatUnit {
        case .none: ""
        case .day: "дн."
        case .week: "нед."
        case .month: "мес."
        case .year: "г."
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { problem = "Введите название."; return }
        guard let amount = Money.parse(amountText), amount > 0 else { problem = "Введите сумму больше нуля."; return }
        guard book.account(draft.accountID) != nil else { problem = "Выберите счёт."; return }
        if draft.type == .transfer, draft.toAccountID == nil || draft.toAccountID == draft.accountID {
            problem = "Выберите другой счёт для перевода."
            return
        }
        if draft.type != .transfer, book.category(draft.categoryID) == nil { problem = "Выберите категорию."; return }
        var payment = draft
        payment.name = name
        payment.amount = amount
        if !hasEnd || payment.repeatUnit == .none { payment.endDate = nil }
        if payment.type == .transfer { payment.categoryID = nil } else { payment.toAccountID = nil }
        store.save(payment)
        close()
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// All budgets together: what is set aside, what is spent and what is left.
struct BudgetTotals: View {
    let budgets: [Budget]
    @Environment(Store.self) private var store

    var body: some View {
        let book = store.book
        let statuses = budgets.map { book.status(of: $0) }
        let limit = statuses.reduce(Minor(0)) { $0 + $1.limit }
        let spent = statuses.reduce(Minor(0)) { $0 + $1.spent }
        let left = limit - spent
        VStack(alignment: .leading, spacing: 10) {
            Text("Всего по бюджетам").headingFont()
            AmountRow(title: "Выделено", value: Money.format(limit, book.baseCurrency), tint: .primary)
            AmountRow(title: "Потрачено", value: Money.format(spent, book.baseCurrency), tint: Palette.expense)
            Divider()
            AmountRow(title: "Осталось", value: Money.format(left, book.baseCurrency), tint: left < 0 ? Palette.expense : Palette.income, bold: true)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

private struct AmountRow: View {
    let title: String
    let value: String
    let tint: Color
    var bold = false

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(bold ? .bold : .semibold).monospacedDigit().foregroundStyle(tint)
        }
    }
}
