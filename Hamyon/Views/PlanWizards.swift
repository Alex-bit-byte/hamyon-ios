import SwiftUI

// A new budget, planned payment, goal, debt or loan is made step by step, as on Android.
// Fixing one that exists stays the single form.

private func shifted(_ date: Date, _ component: Calendar.Component, _ value: Int) -> Date {
    AppCalendar.current.date(byAdding: component, value: value, to: date) ?? date
}

private func labelSummary(_ ids: [UUID], _ book: Book) -> String {
    ids.compactMap { id in book.labels.first { $0.id == id }?.name }.joined(separator: ", ")
}

// MARK: - Budget

struct BudgetWizard: View {
    @Environment(Store.self) private var store
    @State private var draft = Budget(name: "", amount: 0)
    @State private var amountText = ""
    @State private var typedName: String?
    @State private var started = false

    private var book: Book { store.book }

    private var top: [Category] {
        let chosen = draft.categoryIDs.compactMap { book.category($0) }
        return chosen.filter { $0.parentID == nil || !draft.categoryIDs.contains($0.parentID!) }
    }

    private var name: String {
        if let typedName { return typedName }
        if top.isEmpty { return "Все расходы" }
        let names = top.map(\.name)
        return names.count <= 2 ? names.joined(separator: ", ") : names.prefix(2).joined(separator: ", ") + " +\(names.count - 2)"
    }

    /// Always one thing is chosen. Tapping it again lets go: a subcategory gives back its category, a category all expenses.
    private func pick(_ id: UUID) {
        if draft.categoryIDs == [id] {
            draft.categoryIDs = book.category(id)?.parentID.map { [$0] } ?? []
        } else {
            draft.categoryIDs = [id]
        }
    }

    var body: some View {
        let icons = top.map { ($0.icon, $0.color) }
        WizardScreen(firstTitle: "Новый бюджет", title: "Бюджет", count: 3,
                     dirty: !amountText.isEmpty || !draft.categoryIDs.isEmpty || typedName != nil,
                     problemTitle: "Проверьте бюджет",
                     problem: { step in
                         if step == 1, (Money.parse(amountText) ?? 0) <= 0 { return "Введите лимит больше нуля." }
                         if step == 1, draft.period == .once, (draft.end ?? .now) < (draft.start ?? .now) { return "Дата окончания раньше начала." }
                         if step == 2, name.trimmingCharacters(in: .whitespaces).isEmpty { return "Введите название." }
                         return nil
                     },
                     onSave: save) { step in
            switch step {
            case 0:
                WizardPage {
                    WizardQuestion("На что бюджет?", hint: "Выберите одну. Без выбора посчитаются все расходы.")
                    CategoryTiles(kind: .expense, selected: draft.categoryIDs, onPick: pick, onCreated: pick, lockSubcategories: false)
                }
            case 1:
                VStack(spacing: 10) {
                    WizardSummary(text: name, icons: icons).padding(.horizontal, 16)
                    SegmentedChoice("Период", selection: $draft.period, options: BudgetPeriod.allCases.map { ($0, $0.title) })
                    .padding(.horizontal, 16)
                    if draft.period == .once {
                        VStack(spacing: 8) {
                            DatePicker("С", selection: Binding(get: { draft.start ?? .now }, set: { draft.start = $0 }), displayedComponents: .date)
                            DatePicker("По", selection: Binding(get: { draft.end ?? .now }, set: { draft.end = $0 }), displayedComponents: .date)
                        }
                        .card(padding: 14)
                        .padding(.horizontal, 16)
                    }
                    WizardAmount(text: $amountText, currency: book.baseCurrency) {
                        if draft.period == .month,
                           let typical = book.typicalSpending(categoryIDs: draft.categoryIDs, accountIDs: draft.accountIDs, labelIDs: draft.labelIDs) {
                            HStack(spacing: 6) {
                                Image(systemName: "lightbulb").foregroundStyle(Palette.note)
                                Text("Обычно около \(Money.format(typical, book.baseCurrency)) в месяц")
                                    .font(.app(size: 13)).foregroundStyle(Palette.note)
                                Button("Подставить") { amountText = Money.editable(BudgetAdvice.roundedUp(typical)) }
                                    .font(.app(size: 13, weight: .semibold)).buttonStyle(.plain).foregroundStyle(Palette.accent)
                            }
                        }
                    }
                }
            default:
                let per: String = switch draft.period {
                case .week: "в неделю"
                case .month: "в месяц"
                case .year: "в год"
                case .once: "разовый"
                }
                WizardPageWithSummary {
                    WizardSummary(text: Money.format(Money.parse(amountText) ?? 0, book.baseCurrency), icons: icons, note: per)
                } content: {
                    WizardQuestion("Готово, проверьте")
                    TextField("Название", text: Binding(get: { name }, set: { typedName = $0 }))
                        .card(padding: 14)
                    VStack(spacing: 12) {
                        Stepper("Предупредить с \(draft.alertPercent) %", value: $draft.alertPercent, in: 10...100, step: 5)
                        PickerLink {
                            WizardChecklist(title: "Счета", footer: "Ничего не выбрано — учитываются все счета.",
                                            rows: book.sortedAccounts().map { ($0.id, $0.name, $0.kind.icon, AppColors.color($0.color)) },
                                            selection: $draft.accountIDs)
                        } label: {
                            PickerRow(title: "Счета", value: book.sortedAccounts().filter { draft.accountIDs.contains($0.id) }.map(\.name).joined(separator: ", ").nilIfEmpty ?? "Все", icon: "wallet.bifold")
                        }
                        if !book.labels.isEmpty {
                            PickerLink {
                                WizardChecklist(title: "Метки", rows: book.labels.map { ($0.id, $0.name, "tag", AppColors.color($0.color)) },
                                                selection: $draft.labelIDs)
                            } label: {
                                PickerRow(title: "Метки", value: labelSummary(draft.labelIDs, book).nilIfEmpty ?? "Любые", icon: "tag")
                            }
                        }
                    }
                    .card(padding: 14)
                    ColorChoice(selection: $draft.color).card(padding: 14)
                }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            draft.color = book.budgets.count
        }
    }

    private func save() {
        var budget = draft
        budget.name = name.trimmingCharacters(in: .whitespaces)
        budget.amount = Money.parse(amountText) ?? 0
        if budget.period == .once { budget.start = budget.start ?? .now; budget.end = budget.end ?? .now }
        store.save(budget)
    }
}

// MARK: - Planned payment

struct PlannedWizard: View {
    @Environment(Store.self) private var store
    @State private var draft = PlannedPayment(name: "", amount: 0, accountID: UUID(), startDate: .now, remind: true)
    @State private var amountText = ""
    @State private var typedName: String?
    @State private var more = false
    @State private var hasEnd = false
    @State private var started = false

    private enum Step { case amount, category, from, to, when }

    private var book: Book { store.book }
    // As in a new record: an income asks the account first.
    private var steps: [Step] {
        switch draft.type {
        case .expense: [.amount, .category, .from, .when]
        case .income: [.amount, .from, .category, .when]
        case .transfer: [.amount, .from, .to, .when]
        }
    }
    private var category: Category? { book.category(draft.categoryID) }
    private var name: String { typedName ?? (draft.type == .transfer ? RecordType.transfer.title : category?.name ?? "") }
    private var currency: String { book.currency(of: draft.accountID) }

    var body: some View {
        WizardScreen(firstTitle: "Новый платёж", title: draft.type.title, count: steps.count,
                     dirty: !amountText.isEmpty || draft.categoryID != nil || typedName != nil,
                     problemTitle: "Проверьте платёж",
                     problem: { index in
                         switch steps[index] {
                         case .amount: return (Money.parse(amountText) ?? 0) > 0 ? nil : "Введите сумму больше нуля."
                         case .category: return category == nil ? "Выберите категорию." : nil
                         case .from: return book.account(draft.accountID) == nil ? "Выберите счёт." : nil
                         case .to: return draft.toAccountID == nil || draft.toAccountID == draft.accountID ? "Выберите другой счёт для перевода." : nil
                         case .when: return name.trimmingCharacters(in: .whitespaces).isEmpty ? "Введите название." : nil
                         }
                     },
                     onSave: save) { index in
            let step = steps[index]
            let summary = WizardSummary(text: Money.format(Money.parse(amountText) ?? 0, currency),
                                        icons: category.map { [($0.icon, $0.color)] } ?? [], note: category?.name ?? "")
            switch step {
            case .amount:
                VStack(spacing: 10) {
                    SegmentedChoice("Тип", selection: Binding(get: { draft.type }, set: { draft.type = $0; draft.categoryID = nil; draft.toAccountID = nil }), options: RecordType.allCases.map { ($0, $0.title) })
                    .padding(.horizontal, 16)
                    WizardAmount(text: $amountText, currency: currency)
                }
            case .category:
                WizardPageWithSummary { summary } content: {
                    WizardQuestion("Категория")
                    let pick: (UUID) -> Void = { draft.categoryID = $0 }
                    CategoryTiles(kind: draft.type == .income ? .income : .expense, selected: [draft.categoryID].compactMap { $0 }, onPick: pick, onCreated: pick)
                }
            case .from:
                WizardPageWithSummary { summary } content: {
                    WizardQuestion(draft.type == .income ? "Куда придут деньги" : "Откуда платим")
                    AccountTiles(selection: draft.accountID) { draft.accountID = $0 }
                }
            case .to:
                WizardPageWithSummary { summary } content: {
                    WizardQuestion("Куда")
                    AccountTiles(selection: draft.toAccountID, blocked: draft.accountID) { draft.toAccountID = $0 }
                }
            case .when:
                WizardPageWithSummary { summary } content: {
                    WizardQuestion("Как часто?")
                    let units: [RepeatUnit] = [.month, .week, .year, .none]
                    WizardChips(titles: ["Каждый месяц", "Неделя", "Год", "Один раз"],
                                selected: draft.repeatEvery == 1 ? (units.firstIndex(of: draft.repeatUnit) ?? -1) : -1) {
                        draft.repeatUnit = units[$0]
                        draft.repeatEvery = 1
                    }
                    DatePicker("Первый платёж", selection: $draft.startDate, displayedComponents: .date).card(padding: 14)
                    TextField("Название", text: Binding(get: { name }, set: { typedName = $0 })).card(padding: 14)
                    VStack(spacing: 12) {
                        Toggle("Записывать самому", isOn: $draft.autoConfirm)
                        Toggle("Напоминать", isOn: $draft.remind)
                        Button { withAnimation { more.toggle() } } label: {
                            HStack {
                                Text("Подробности")
                                Spacer()
                                Image(systemName: more ? "chevron.up" : "chevron.down").foregroundStyle(Palette.note)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if more { details }
                    }
                    .card(padding: 14)
                }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            if let first = book.sortedAccounts().first { draft.accountID = first.id }
        }
    }

    @ViewBuilder private var details: some View {
        Divider()
        Picker("Повтор", selection: $draft.repeatUnit) {
            ForEach(RepeatUnit.allCases) { Text($0.title).tag($0) }
        }
        if draft.repeatUnit != .none {
            Stepper("Каждые \(draft.repeatEvery)", value: $draft.repeatEvery, in: 1...36)
            Toggle("Есть дата окончания", isOn: Binding(get: { hasEnd }, set: {
                hasEnd = $0
                draft.endDate = $0 ? shifted(draft.startDate, .month, 12) : nil
            }))
            if hasEnd {
                DatePicker("Последний платёж не позже", selection: Binding(get: { draft.endDate ?? .now }, set: { draft.endDate = $0 }), displayedComponents: .date)
            }
        }
        if draft.remind {
            Toggle("Накануне", isOn: Binding(get: { draft.remindsDayBefore }, set: { draft.remindDayBefore = $0 }))
            Toggle("В день платежа", isOn: Binding(get: { draft.remindsOnDay }, set: { draft.remindOnDay = $0 }))
        }
        TextField("Получатель", text: $draft.payee)
        TextField("Заметка", text: $draft.note, axis: .vertical)
        PickerLink {
            LabelPicker(selection: $draft.labelIDs)
        } label: {
            PickerRow(title: "Метки", value: labelSummary(draft.labelIDs, book).nilIfEmpty ?? "Нет", icon: "tag")
        }
    }

    private func save() {
        var payment = draft
        payment.name = name.trimmingCharacters(in: .whitespaces)
        payment.amount = Money.parse(amountText) ?? 0
        if !hasEnd || payment.repeatUnit == .none { payment.endDate = nil }
        if payment.type == .transfer { payment.categoryID = nil } else { payment.toAccountID = nil }
        store.save(payment)
    }
}

// MARK: - Presets

private struct Preset {
    let title: String
    let icon: String
    let color: Int
    var name: String?
}

private let goalPresets = [
    Preset(title: "Отпуск", icon: "airplane", color: 2, name: "Отпуск"),
    Preset(title: "Телефон", icon: "iphone", color: 3, name: "Телефон"),
    Preset(title: "Машина", icon: "car.fill", color: 4, name: "Машина"),
    Preset(title: "Ремонт", icon: "wrench.and.screwdriver.fill", color: 1, name: "Ремонт"),
    Preset(title: "Свадьба", icon: "heart.fill", color: 5, name: "Свадьба"),
    Preset(title: "Подушка", icon: "leaf.fill", color: 0, name: "Подушка"),
    Preset(title: "Учёба", icon: "graduationcap.fill", color: 6, name: "Учёба"),
    Preset(title: "Жильё", icon: "house.fill", color: 9, name: "Жильё"),
    Preset(title: "Своё", icon: "star.fill", color: 7, name: nil),
]

private let loanPresets = [
    Preset(title: "Телефон", icon: "iphone", color: 3, name: "Кредит за телефон"),
    Preset(title: "Машина", icon: "car.fill", color: 4, name: "Автокредит"),
    Preset(title: "Ипотека", icon: "house.fill", color: 2, name: "Ипотека"),
    Preset(title: "Рассрочка", icon: "bag.fill", color: 7, name: "Рассрочка"),
    Preset(title: "Наличными", icon: "banknote.fill", color: 0, name: "Кредит наличными"),
    Preset(title: "Свой", icon: "star.fill", color: 9, name: nil),
]

private struct PresetTiles: View {
    let presets: [Preset]
    let selected: Int
    let onPick: (Int) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(presets.indices, id: \.self) { i in
                WizardTile(icon: presets[i].icon, tint: AppColors.color(presets[i].color), name: presets[i].title, on: i == selected) { onPick(i) }
            }
        }
    }
}

// MARK: - Goal

struct GoalWizard: View {
    @Environment(Store.self) private var store
    @State private var draft = Goal(name: "", target: 0)
    @State private var targetText = ""
    @State private var savedText = ""
    @State private var preset = -1
    @State private var editingSaved = false
    /// Months to the date: -1 none, 0 own date.
    @State private var months = 6
    @State private var date = shifted(.now, .month, 6)
    @State private var more = false
    @State private var started = false

    private var book: Book { store.book }
    private var target: Minor { Money.parse(targetText) ?? 0 }
    private var saved: Minor { Money.parse(savedText) ?? 0 }

    private func result() -> Goal {
        var goal = draft
        goal.name = goal.name.trimmingCharacters(in: .whitespaces)
        goal.target = target
        goal.saved = saved
        goal.desiredDate = months < 0 ? nil : date
        return goal
    }

    var body: some View {
        let icons = [(draft.icon, draft.color)]
        let currency = book.baseCurrency
        WizardScreen(firstTitle: "Новая цель", title: "Цель", count: 3,
                     dirty: !draft.name.isEmpty || !targetText.isEmpty,
                     problemTitle: "Проверьте цель",
                     problem: { step in
                         if step == 0, draft.name.trimmingCharacters(in: .whitespaces).isEmpty { return "Введите название." }
                         if step == 1, target <= 0 { return "Введите сумму цели больше нуля." }
                         return nil
                     },
                     onSave: { store.save(result()) }) { step in
            switch step {
            case 0:
                WizardPage {
                    WizardQuestion("На что копим?")
                    PresetTiles(presets: goalPresets, selected: preset) { i in
                        preset = i
                        draft.icon = goalPresets[i].icon
                        draft.color = goalPresets[i].color
                        draft.name = goalPresets[i].name ?? ""
                    }
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Отпуск»")).accessibilityLabel("Название").card(padding: 14)
                }
            case 1:
                VStack(spacing: 10) {
                    WizardSummary(text: draft.name, icons: icons).padding(.horizontal, 16)
                    WizardQuestion(editingSaved ? "Сколько уже есть?" : "Сколько нужно?").padding(.horizontal, 12)
                    WizardAmount(text: editingSaved ? $savedText : $targetText, currency: currency) {
                        let other = editingSaved ? "К сумме цели: \(Money.format(target, currency))"
                            : saved > 0 ? "Уже есть: \(Money.format(saved, currency))" : "Уже есть сколько-то"
                        WizardChips(titles: [other], selected: -1) { _ in editingSaved.toggle() }
                    }
                }
            default:
                WizardPageWithSummary {
                    WizardSummary(text: Money.format(target, currency), icons: icons, note: draft.name)
                } content: {
                    WizardQuestion("Когда нужны деньги?")
                    let options = [3, 6, 12, -1]
                    WizardChips(titles: ["3 месяца", "6 месяцев", "Год", "Без срока"], selected: options.firstIndex(of: months) ?? -1) {
                        months = options[$0]
                        if months > 0 { date = shifted(.now, .month, months) }
                    }
                    if months >= 0 {
                        DatePicker("Накопить к", selection: Binding(get: { date }, set: { date = $0; months = 0 }), displayedComponents: .date)
                            .card(padding: 14)
                    }
                    if let monthly = Book.monthlyNeeded(for: result()) {
                        WizardResult(title: "Откладывать в месяц", value: "≈ " + Money.format(monthly, currency),
                                     note: "осталось собрать \(Money.format(max(0, target - saved), currency))")
                    }
                    VStack(spacing: 12) {
                        Button { withAnimation { more.toggle() } } label: {
                            HStack {
                                Text("Цвет и заметка")
                                Spacer()
                                Image(systemName: more ? "chevron.up" : "chevron.down").foregroundStyle(Palette.note)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if more {
                            ColorChoice(selection: $draft.color)
                            IconChoice(selection: $draft.icon, tint: AppColors.color(draft.color))
                            TextField("Заметка", text: $draft.note, axis: .vertical)
                        }
                    }
                    .card(padding: 14)
                }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            draft.color = book.goals.count
        }
    }
}

// MARK: - Debt

struct DebtWizard: View {
    @Environment(Store.self) private var store
    @State private var draft = Debt(direction: .lent, person: "", accountID: UUID(), amount: 0, date: .now)
    @State private var amountText = ""
    /// 0 a week, 1 a month, 2 own date, 3 none. A week and a month count from the date of the debt.
    @State private var due = 1
    @State private var customDue = shifted(.now, .month, 1)
    @State private var started = false
    @FocusState private var personFocused: Bool

    private var book: Book { store.book }
    private var lent: Bool { draft.direction == .lent }

    private var dueDate: Date? {
        switch due {
        case 0: shifted(draft.date, .weekOfYear, 1)
        case 1: shifted(draft.date, .month, 1)
        case 2: customDue
        default: nil
        }
    }

    var body: some View {
        let money = Money.format(Money.parse(amountText) ?? 0, book.currency(of: draft.accountID))
        WizardScreen(firstTitle: "Новый долг", title: "Долг", count: 3,
                     dirty: !amountText.isEmpty || !draft.person.isEmpty,
                     problemTitle: "Проверьте долг",
                     problem: { step in
                         if step == 0, (Money.parse(amountText) ?? 0) <= 0 { return "Введите сумму больше нуля." }
                         if step == 1, draft.person.trimmingCharacters(in: .whitespaces).isEmpty { return "Укажите, кто должен или кому." }
                         if step == 2, book.account(draft.accountID) == nil { return "Выберите счёт." }
                         return nil
                     },
                     onSave: save) { step in
            switch step {
            case 0:
                VStack(spacing: 10) {
                    SegmentedChoice("Направление", selection: $draft.direction, options: [(DebtDirection.lent, "Я дал в долг"), (DebtDirection.borrowed, "Я взял в долг")])
                    .padding(.horizontal, 16)
                    WizardAmount(text: $amountText, currency: book.currency(of: draft.accountID), tint: Palette.loan)
                }
            case 1:
                WizardPageWithSummary {
                    WizardSummary(text: money, note: lent ? "дал в долг" : "взял в долг")
                } content: {
                    WizardQuestion(lent ? "Кому дали?" : "У кого взяли?")
                    TextField("Имя", text: $draft.person, prompt: Text("Например, «Брат»")).accessibilityLabel("Имя")
                        .focused($personFocused)
                        .card(padding: 14)
                        .task {
                            try? await Task.sleep(for: .milliseconds(450))
                            if draft.person.isEmpty { personFocused = true }
                        }
                    let people = Array(NSOrderedSet(array: book.debts.sorted { $0.date > $1.date }.map(\.person)).compactMap { $0 as? String }.prefix(8))
                    if !people.isEmpty {
                        WizardCaption("Раньше записывали")
                        WizardChips(titles: people, selected: people.firstIndex(of: draft.person) ?? -1) { draft.person = people[$0] }
                    }
                }
            default:
                WizardPageWithSummary {
                    WizardSummary(text: money, note: "→ " + draft.person.trimmingCharacters(in: .whitespaces))
                } content: {
                    WizardQuestion(lent ? "С какого счёта?" : "На какой счёт?")
                    AccountTiles(selection: draft.accountID) { draft.accountID = $0 }
                    WizardCaption("Вернуть до")
                    WizardChips(titles: ["Неделя", "Месяц", "Дата", "Без срока"], selected: due) { due = $0 }
                    VStack(spacing: 10) {
                        if due == 2 { DatePicker("Вернуть до", selection: $customDue, displayedComponents: .date) }
                        DatePicker("Дата долга", selection: $draft.date, displayedComponents: .date)
                    }
                    .card(padding: 14)
                    TextField("За что", text: $draft.note, axis: .vertical).card(padding: 14)
                }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            if let first = book.sortedAccounts().first { draft.accountID = first.id }
        }
    }

    private func save() {
        var debt = draft
        debt.person = debt.person.trimmingCharacters(in: .whitespaces)
        debt.amount = Money.parse(amountText) ?? 0
        debt.dueDate = dueDate
        store.save(debt)
    }
}

// MARK: - Loan

struct LoanWizard: View {
    @Environment(Store.self) private var store
    @State private var draft = Loan(name: "", principal: 0, annualRate: 0, termMonths: 12, start: .now,
                                    firstPayment: shifted(.now, .month, 1), accountID: UUID(), remind: true)
    @State private var principalText = ""
    @State private var rateText = "24"
    @State private var termText = "12"
    @State private var ownRate = false
    @State private var ownTerm = false
    @State private var customText = ""
    @State private var ownPayment = false
    @State private var credit = false
    @State private var preset = -1
    /// Until the first payment date is touched, it follows the receiving date by a month.
    @State private var firstTouched = false
    @State private var paidByHand: Int?
    @State private var started = false

    private let rateOptions = ["0", "18", "24", "28"]
    private let termOptions = [6, 12, 18, 24]

    private var book: Book { store.book }
    private var principal: Minor { Money.parse(principalText) ?? 0 }
    private var rate: Decimal? {
        let clean = rateText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, let value = Decimal(string: clean), value >= 0, value <= 1000 else { return nil }
        return value
    }
    private var term: Int { Int(termText) ?? 0 }
    private var pastCount: Int { LoanMath.pastPayments(firstPayment: draft.firstPayment, termMonths: term) }
    /// Payments made before the loan was added: those dated before today, unless the user says otherwise.
    private var paid: Int { min(paidByHand ?? pastCount, term) }
    private var custom: Minor? { draft.scheme == .annuity ? Money.parse(customText).flatMap { $0 > 0 ? $0 : nil } : nil }
    private var schedule: [LoanInstallment] {
        LoanMath.schedule(principal: principal, annualRate: rate ?? 0, termMonths: term, scheme: draft.scheme,
                          firstPayment: draft.firstPayment, fixedPayment: custom)
    }

    var body: some View {
        let currency = book.currency(of: draft.accountID)
        let rows = schedule
        let payment = rows.first?.payment ?? 0
        let icons = preset >= 0 ? [(loanPresets[preset].icon, loanPresets[preset].color)] : []
        WizardScreen(firstTitle: "Новый кредит", title: "Кредит", count: 4,
                     dirty: !principalText.isEmpty || !draft.name.isEmpty,
                     problemTitle: "Проверьте кредит",
                     problem: { step in
                         if step == 0, principal <= 0 { return "Введите сумму кредита больше нуля." }
                         if step == 1, draft.name.trimmingCharacters(in: .whitespaces).isEmpty { return "Введите название кредита." }
                         if step == 2, rate == nil { return "Ставка должна быть числом от 0 до 1000." }
                         if step == 2, term <= 0 { return "Укажите срок кредита." }
                         if step == 2, let custom, let rate, Decimal(custom) <= Decimal(principal) * rate / 100 / 12 {
                             return "Платёж меньше процентов за первый месяц: так кредит не погасится."
                         }
                         if step == 3, book.account(draft.accountID) == nil { return "Выберите счёт." }
                         return nil
                     },
                     onSave: save) { step in
            switch step {
            case 0:
                VStack(spacing: 10) {
                    WizardQuestion("Сколько взяли?").padding(.horizontal, 12)
                    WizardAmount(text: $principalText, currency: currency, tint: Palette.expense)
                }
            case 1:
                WizardPageWithSummary { WizardSummary(text: Money.format(principal, currency)) } content: {
                    WizardQuestion("Какой кредит?")
                    PresetTiles(presets: loanPresets, selected: preset) { i in
                        preset = i
                        draft.name = loanPresets[i].name ?? ""
                        draft.color = loanPresets[i].color
                    }
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Кредит на машину»")).accessibilityLabel("Название").card(padding: 14)
                    TextField("Банк (необязательно)", text: $draft.lender).card(padding: 14)
                }
            case 2:
                WizardPageWithSummary {
                    WizardSummary(text: Money.format(principal, currency), icons: icons, note: preset >= 0 ? loanPresets[preset].title : "")
                } content: {
                    WizardQuestion("Ставка в год")
                    WizardChips(titles: rateOptions.map { "\($0) %" } + ["Своя"], selected: ownRate ? rateOptions.count : (rateOptions.firstIndex(of: rateText) ?? -1)) {
                        ownRate = $0 == rateOptions.count
                        rateText = ownRate ? "" : rateOptions[$0]
                    }
                    if ownRate {
                        TextField("Ставка, %", text: $rateText).amountOnly($rateText).card(padding: 14)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                    WizardQuestion("Срок")
                    WizardChips(titles: termOptions.map { "\($0) мес." } + ["Свой"], selected: ownTerm ? termOptions.count : (termOptions.firstIndex(of: term) ?? -1)) {
                        ownTerm = $0 == termOptions.count
                        termText = ownTerm ? "" : String(termOptions[$0])
                    }
                    if ownTerm {
                        TextField("Месяцев", text: $termText)
                            .onChange(of: termText) { _, value in
                                let clean = String(value.filter(\.isNumber).prefix(3))
                                if clean != value { termText = clean }
                            }
                            .card(padding: 14)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                    }
                    SegmentedChoice("Схема", selection: $draft.scheme, options: [(LoanScheme.annuity, "Равные платежи"), (LoanScheme.differentiated, "Убывающие")])
                    if payment > 0 {
                        let total = rows.reduce(Minor(0)) { $0 + $1.payment }
                        WizardResult(title: "Платёж в месяц", value: "≈ " + Money.format(payment, currency),
                                     note: "всего ≈ \(Money.format(total, currency)) · переплата ≈ \(Money.format(max(0, total - principal), currency))")
                    }
                    if draft.scheme == .annuity {
                        VStack(spacing: 10) {
                            Button { withAnimation { ownPayment.toggle() } } label: {
                                HStack {
                                    Text("У банка другая сумма?")
                                    Spacer()
                                    Text("Указать").foregroundStyle(Palette.note)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if ownPayment {
                                TextField("Платёж в месяц", text: $customText).amountOnly($customText)
                                    #if os(iOS)
                                    .keyboardType(.decimalPad)
                                    #endif
                            }
                        }
                        .card(padding: 14)
                    }
                }
            default:
                WizardPageWithSummary {
                    WizardSummary(text: Money.format(payment, currency), icons: icons, note: "в месяц · \(term) мес.")
                } content: {
                    WizardQuestion("Откуда платить?")
                    AccountTiles(selection: draft.accountID) { draft.accountID = $0 }
                    VStack(spacing: 10) {
                        DatePicker("Получен", selection: Binding(get: { draft.start }, set: {
                            draft.start = $0
                            if !firstTouched { draft.firstPayment = shifted($0, .month, 1) }
                        }), displayedComponents: .date)
                        DatePicker("Первый платёж", selection: Binding(get: { draft.firstPayment }, set: {
                            firstTouched = true
                            draft.firstPayment = $0
                        }), displayedComponents: .date)
                    }
                    .card(padding: 14)
                    if pastCount > 0 || paid > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            Stepper("Уже выплачено платежей: \(paid)", value: Binding(get: { paid }, set: { paidByHand = $0 }), in: 0...max(1, term))
                            Text("В записи они не попадут.").font(.app(.footnote)).foregroundStyle(Palette.note)
                        }
                        .card(padding: 14)
                    }
                    VStack(spacing: 10) {
                        Toggle("Зачислить сумму на счёт", isOn: $credit)
                        Toggle("Напоминать", isOn: $draft.remind)
                        Toggle("Списывать самому", isOn: $draft.autoPay)
                    }
                    .card(padding: 14)
                    TextField("Заметка", text: $draft.note, axis: .vertical).card(padding: 14)
                }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            if let first = book.sortedAccounts().first { draft.accountID = first.id }
            draft.color = book.allLoans.count
        }
    }

    private func save() {
        var loan = draft
        loan.name = loan.name.trimmingCharacters(in: .whitespaces)
        loan.lender = loan.lender.trimmingCharacters(in: .whitespaces)
        loan.principal = principal
        loan.annualRate = rate ?? 0
        loan.termMonths = term
        loan.customPayment = custom
        loan.handled = paid
        store.save(loan, creditToAccount: credit)
    }
}

// MARK: - Entry points

// A new one is made in steps, an existing one is fixed in the single form.

struct BudgetScreen: View {
    let budget: Budget?
    var onDelete: () -> Void = {}
    var body: some View {
        if let budget { BudgetForm(budget: budget, onDelete: onDelete) } else { BudgetWizard() }
    }
}

struct PlannedScreen: View {
    let payment: PlannedPayment?
    var body: some View {
        if let payment { PlannedForm(payment: payment) } else { PlannedWizard() }
    }
}

struct GoalScreen: View {
    let goal: Goal?
    var body: some View {
        if let goal { GoalForm(goal: goal) } else { GoalWizard() }
    }
}

struct DebtScreen: View {
    let debt: Debt?
    var body: some View {
        if let debt { DebtForm(debt: debt) } else { DebtWizard() }
    }
}

struct LoanScreen: View {
    let loan: Loan?
    var body: some View {
        if let loan { LoanForm(loan: loan) } else { LoanWizard() }
    }
}
