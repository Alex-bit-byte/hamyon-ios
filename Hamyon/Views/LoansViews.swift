import SwiftUI

// MARK: - Helpers

private func rateText(_ rate: Decimal) -> String {
    rate.formatted(.number.precision(.fractionLength(0...2)).locale(Language.shared.locale))
}

private func parseRate(_ text: String) -> Decimal? {
    let clean = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
    guard !clean.isEmpty, let value = Decimal(string: clean), value >= 0, value <= 1000 else { return nil }
    return value
}

private func termTitle(_ months: Int) -> String {
    let years = months / 12, rest = months % 12
    switch (years, rest) {
    case (0, _): return tr("\(rest) мес.")
    case (_, 0): return tr("\(years) лет")
    default: return tr("\(years) г. \(rest) мес.")
    }
}

// MARK: - List

struct LoansView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var paywall: PlusFeature?
    @State private var deleting: Loan?
    @State private var search = ""
    /// The month as a calendar of payments instead of the list.
    @State private var showingCalendar = false
    @State private var month = Period(mode: .month)
    @State private var selectedDay: Date?

    var body: some View {
        let book = store.book
        // One calculation of the schedule per loan: everything below reads it.
        let loans = book.loans(matching: search).map { (loan: $0, summary: book.summary(of: $0)) }
        List {
            if book.allLoans.isEmpty {
                ListSection {
                    EmptyHint(title: tr("Кредитов нет"),
                              message: tr("Укажите сумму, ставку и срок: Hamyon посчитает платёж, покажет график и напомнит о каждом платеже."),
                              icon: "percent", actionTitle: tr("Добавить кредит")) { Entitlements.shared.attempt(.loans, in: book, paywall: { paywall = $0 }) { adding = true } }
                }
                .cardRows()
            }
            if !book.allLoans.isEmpty {
                ListSection { ListSearchField(prompt: tr("Поиск по кредитам"), text: $search) }
                if showingCalendar {
                    calendarSections(loans, book: book)
                } else if loans.isEmpty {
                    ListSection {
                        EmptyHint(title: tr("Ничего не найдено"), message: tr("Нет кредитов с таким названием или банком."), icon: "magnifyingglass")
                    }
                    .cardRows()
                } else {
                    listSections(loans, book: book)
                }
            }
        }
        .appListStyle()
        .pullToAdd { Entitlements.shared.attempt(.loans, in: store.book, paywall: { paywall = $0 }) { adding = true } }
        .navigationTitle(tr("Кредиты"))
        .inlineTitle()
        .appDialog(item: $deleting, title: { tr("Удалить кредит «\($0.name)»?") }, message: { _ in tr("Уже сделанные записи останутся.") },
                   choices: { loan in [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(loan: loan.id) }] })
        .onChange(of: showingCalendar) {
            month = Period(mode: .month)
            selectedDay = nil
        }
        .toolbar {
            if !book.allLoans.isEmpty {
                ToolbarItem(placement: .automatic) { CalendarButton(shown: $showingCalendar) }
            }
            ToolbarItem(placement: .primaryAction) { Button { Entitlements.shared.attempt(.loans, in: book, paywall: { paywall = $0 }) { adding = true } } label: { Label("Новый кредит", systemImage: "plus") } }
        }
        .entryPanel(isPresented: $adding, height: 760) { LoanScreen(loan: nil).appAppearance() }
        .paywall($paywall)
    }

    /// The month of payments, what it costs, and the events of the chosen day or of the whole month.
    @ViewBuilder private func calendarSections(_ loans: [(loan: Loan, summary: LoanSummary)], book: Book) -> some View {
        let all = book.events(of: loans, in: month.range)
        let ofDay = all.filter { $0.date.startOfDay == selectedDay }
        // The chosen day may have nothing left after a search or a change.
        let shown = ofDay.isEmpty ? all : ofDay
        ListSection { LoansCalendar(month: $month, events: all, selected: $selectedDay) }.cardRows()
        ListSection {
            AmountLine(title: tr("Платежи за месяц"), amount: Money.double(book.spending(on: all)), tint: Palette.expense)
        }
        .cardRows()
        ListSection {
            if shown.isEmpty { Text("В этом месяце платежей нет").foregroundStyle(Palette.note) }
            ForEach(shown) { event in
                VStack(alignment: .leading, spacing: 10) {
                    NavigationLink { LoanDetailView(loanID: event.loan.id) } label: { LoanEventRow(event: event, book: book) }
                    if case .payment(let row, isNext: true) = event.kind { payButton(row, of: event.loan, book: book) }
                }
                .deleteSwipe { deleting = event.loan }
            }
        }
        .cardRows()
    }

    /// Only once the day of the payment has come.
    @ViewBuilder private func payButton(_ next: LoanInstallment, of loan: Loan, book: Book) -> some View {
        if next.date.startOfDay <= Date.now.startOfDay {
            Button { store.payNextInstallment(of: loan.id) } label: {
                Label("Записать платёж \(Money.format(next.payment, book.currency(of: loan.accountID)))", systemImage: "checkmark")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accentStrong)
        }
    }

    @ViewBuilder private func listSections(_ loans: [(loan: Loan, summary: LoanSummary)], book: Book) -> some View {
        let active = loans.filter { $0.summary.remaining > 0 }
        let closed = loans.filter { $0.summary.remaining == 0 }
        if !active.isEmpty {
            ListSection {
                ForEach(active, id: \.loan.id) { loan, summary in
                    VStack(alignment: .leading, spacing: 10) {
                        NavigationLink { LoanDetailView(loanID: loan.id) } label: { LoanRow(loan: loan, summary: summary, book: book) }
                        if let next = summary.nextInstallment { payButton(next, of: loan, book: book) }
                    }
                    .deleteSwipe { deleting = loan }
                }
            } header: {
                HStack {
                    Text("Действующие")
                    Spacer()
                    let total = active.reduce(Minor(0)) { $0 + book.toBase($1.summary.remaining, book.currency(of: $1.loan.accountID)) }
                    Text(Money.format(total, book.baseCurrency)).monospacedDigit()
                }
            }
            .cardRows()
        }
        if !closed.isEmpty {
            ListSection(tr("Выплаченные")) {
                ForEach(closed, id: \.loan.id) { loan, summary in
                    NavigationLink { LoanDetailView(loanID: loan.id) } label: { LoanRow(loan: loan, summary: summary, book: book) }
                        .deleteSwipe { deleting = loan }
                }
            }
            .cardRows()
        }
    }
}

struct LoanRow: View {
    let loan: Loan
    let summary: LoanSummary
    let book: Book

    var body: some View {
        let currency = book.currency(of: loan.accountID)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                IconBadge(icon: "percent", tint: AppColors.color(loan.color), size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loan.name).font(.rowTitle).lineLimit(1)
                    Text([loan.lender, tr("\(rateText(loan.annualRate)) % годовых")].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.app(.footnote)).foregroundStyle(Palette.note).lineLimit(1)
                }
                Spacer()
                Text("\(Int((summary.progress * 100).rounded())) %").font(.app(.headline).monospacedDigit())
            }
            ProgressBar(value: summary.progress, warnAt: 2, tint: AppColors.color(loan.color))
            HStack {
                if let next = summary.nextInstallment {
                    Text("Платёж \(Money.format(next.payment, currency)) · \(next.date.dayTitle.lowercased())")
                } else {
                    Text("Выплачен")
                }
                Spacer()
                Text("Осталось \(Money.format(summary.remaining, currency))").fontWeight(.semibold)
            }
            .font(.app(.footnote)).foregroundStyle(Palette.note).monospacedDigit()
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct LoanDetailView: View {
    let loanID: UUID
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var paidAhead = false
    @State private var confirmingDelete = false

    var body: some View {
        let book = store.book
        if let loan = book.loan(loanID) {
            let currency = book.currency(of: loan.accountID)
            let summary = book.summary(of: loan)
            List {
                ListSection {
                    VStack(alignment: .leading, spacing: 12) {
                        Text([loan.lender, tr("\(rateText(loan.annualRate)) % годовых, \(termTitle(loan.termMonths))")].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.app(.subheadline).weight(.semibold)).foregroundStyle(Palette.note)
                        HeroAmount(caption: tr("Осталось выплатить"), amount: summary.remaining, currency: currency)
                        ProgressBar(value: summary.progress, warnAt: 2, tint: AppColors.color(loan.color))
                        AmountLine(title: tr("Сумма кредита"), amount: Money.double(loan.principal))
                        AmountLine(title: tr("Основной долг выплачен"), amount: Money.double(summary.paidPrincipal), tint: Palette.income)
                        AmountLine(title: tr("Проценты выплачены"), amount: Money.double(summary.paidInterest), tint: Palette.loan)
                        AmountLine(title: tr("Переплата за весь срок"), amount: Money.double(summary.overpayment), tint: Palette.expense)
                        HStack { Text("Тип платежа").foregroundStyle(Palette.note); Spacer(); Text(loan.scheme == .annuity && loan.customPayment != nil ? tr("Аннуитетный (платёж вручную)") : loan.scheme.title) }
                        HStack { Text("Списание").foregroundStyle(Palette.note); Spacer(); Text(loan.autoPay ? "Автоматически" : "С подтверждением") }
                        if !loan.note.isEmpty { Text(loan.note).foregroundStyle(Palette.note) }
                    }
                }
                .cardRows()
                if let next = summary.nextInstallment {
                    ListSection {
                        Button { store.payNextInstallment(of: loan.id) } label: {
                            HStack {
                                Label("Записать платёж", systemImage: "checkmark.circle")
                                Spacer()
                                Text(Money.format(next.payment, currency)).foregroundStyle(Palette.note).monospacedDigit()
                            }
                        }
                        Button { paidAhead = true } label: { Label("Досрочный платёж", systemImage: "bolt.circle") }
                    } footer: {
                        Text("Ближайший платёж — \(next.date.shortDate) Он запишется расходом со счёта «\(book.account(loan.accountID)?.name ?? "")». Досрочный платёж уменьшает следующие платежи, срок остаётся.")
                    }
                    .cardRows()
                }
                ListSection(tr("График платежей")) {
                    ForEach(summary.schedule) { row in
                        installmentRow(row, isNext: row.index == summary.nextInstallment?.index, currency: currency)
                    }
                }
                .cardRows()
                ListSection {
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Удалить кредит", systemImage: "trash").foregroundStyle(Palette.expense)
                    }
                }
                .cardRows()
            }
            .appListStyle()
            .navigationTitle(loan.name)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .automatic) { Button { editing = true } label: { Label("Изменить", systemImage: "pencil") } }
            }
            .entryPanel(isPresented: $editing, height: 760) { LoanScreen(loan: loan).appAppearance() }
            .entryPanel(isPresented: $paidAhead, height: 520) { ExtraPaymentForm(loan: loan).appAppearance() }
            .appDialog(isPresented: $confirmingDelete, title: tr("Удалить кредит «\(loan.name)»?"),
                       message: tr("Он исчезнет из списка и напоминаний. Записи о платежах останутся обычными записями."),
                       choices: [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(loan: loan.id); dismiss() }])
        } else {
            EmptyHint(title: tr("Кредит удалён"), message: "", icon: "trash")
        }
    }

    private func installmentRow(_ row: LoanInstallment, isNext: Bool, currency: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: row.isPaid ? "checkmark.circle.fill" : isNext ? "circle.inset.filled" : "circle")
                .foregroundStyle(row.isPaid ? Palette.income : isNext ? Palette.accent : Palette.note)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.date.shortDate).fontWeight(isNext ? .semibold : .regular)
                Text("долг \(Money.format(row.principal, currency))")
                    .font(.app(.caption)).foregroundStyle(Palette.note).lineLimit(1)
                Text("проценты \(Money.format(row.interest, currency))")
                    .font(.app(.caption)).foregroundStyle(Palette.note).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.format(row.payment, currency)).fontWeight(.semibold).monospacedDigit()
                Text("остаток \(Money.format(row.balanceAfter, currency))").font(.app(.caption)).foregroundStyle(Palette.note).monospacedDigit()
            }
        }
        .opacity(row.isPaid ? 0.6 : 1)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Extra payment

struct ExtraPaymentForm: View {
    let loan: Loan
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var leaving = LeaveQuestion()
    @State private var amountText = ""
    @State private var date = Date.now
    @State private var keypadShown = true
    @State private var problem: String?

    private var entry: [AnyHashable] { [Money.parse(amountText) ?? 0] }

    var body: some View {
        let book = store.book
        let summary = book.summary(of: loan)
        FormChrome {
            Form {
                ListSection {
                    AmountInput(title: tr("Сумма досрочного платежа"), text: $amountText, tint: Palette.loan,
                                currency: book.currency(of: loan.accountID), keypadShown: $keypadShown)
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                } footer: {
                    Text("Осталось выплатить: \(Money.format(summary.remaining, book.currency(of: loan.accountID))). Срок кредита не меняется, платежи станут меньше.")
                }
                .cardRows()
                ListSection {
                    Button("Погасить всё") { amountText = Money.editable(summary.remaining) }
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(tr("Досрочный платёж")) {
                Button("Отмена") { leaving.cancel(entry) { close() } }
            } confirm: {
                Button("Записать") {
                    guard let amount = Money.parse(amountText), amount > 0 else { problem = tr("Введите сумму больше нуля."); return }
                    guard amount <= summary.remaining else { problem = tr("Сумма больше остатка долга."); return }
                    store.addExtraPayment(to: loan.id, amount: amount, date: date)
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .onFirstAppear { leaving.open(with: entry) }
            .leaveGuard($leaving, entry: entry, isNew: true) { close() }
            .alert(tr("Проверьте платёж"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }
}

// MARK: - Form

struct LoanForm: View {
    let loan: Loan?
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var leaving = LeaveQuestion()
    @State private var draft = Loan(name: "", principal: 0, annualRate: 0, termMonths: 12, start: .now, firstPayment: .now, accountID: UUID())
    @State private var amountText = ""
    @State private var rate = ""
    @State private var credit = true
    @State private var firstPaymentChosen = false
    @State private var paidChosen = false
    @State private var paymentText = ""
    @State private var paymentEdited = false
    @State private var keypadShown = false
    @FocusState private var nameFocused: Bool
    @State private var amountFocus = false
    @State private var problem: String?

    private var calculated: Minor? {
        guard let principal = Money.parse(amountText), principal > 0, let annual = parseRate(rate) ?? (rate.isEmpty ? 0 : nil) else { return nil }
        return LoanMath.calculatedPayment(principal: principal, annualRate: annual, termMonths: draft.termMonths,
                                          scheme: draft.scheme, firstPayment: draft.firstPayment)
    }

    /// The payment typed by the user, when it differs from the calculated one.
    private var custom: Minor? {
        guard draft.scheme == .annuity, paymentEdited, let typed = Money.parse(paymentText), typed > 0, typed != calculated else { return nil }
        return typed
    }

    /// Fills the payment field from the terms, unless the user has typed their own.
    private func refreshPayment() {
        guard !paymentEdited else { return }
        paymentText = calculated.map { Money.editable($0) } ?? ""
    }

    /// Payments dated before today: for a loan taken earlier they were made outside the app.
    private var pastCount: Int {
        LoanMath.pastPayments(firstPayment: draft.firstPayment, termMonths: draft.termMonths)
    }

    private var years: Binding<Int> {
        Binding(get: { draft.termMonths / 12 }, set: { draft.termMonths = max(1, $0 * 12 + draft.termMonths % 12) })
    }

    private var months: Binding<Int> {
        Binding(get: { draft.termMonths % 12 }, set: { draft.termMonths = max(1, draft.termMonths / 12 * 12 + $0) })
    }

    /// The payment counts only when it differs from the calculated one: that one follows the terms by itself.
    private var entry: [AnyHashable] { [draft, Money.parse(amountText) ?? 0, parseRate(rate) ?? 0, credit, custom] }

    var body: some View {
        let book = store.book
        let currency = book.currency(of: draft.accountID)
        FormChrome {
            Form {
                ListSection {
                    TextField("Название", text: $draft.name, prompt: Text("Например, «Автокредит»"))
                        .accessibilityLabel("Название")
                        .firstField($nameFocused, goToAmount: $amountFocus, startsFocused: draft.name.isEmpty)
                    AmountInput(title: tr("Сумма кредита"), text: $amountText, tint: Palette.loan, currency: currency,
                                keypadShown: $keypadShown, autofocus: false, takeFocus: $amountFocus)
                    HStack {
                        Text("Ставка, % годовых")
                        TextField("", text: $rate, prompt: Text("0"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .amountOnly($rate)
                    }
                    TextField("Банк или кто выдал", text: $draft.lender)
                }
                .cardRows()
                ListSection {
                    Stepper("Лет: \(years.wrappedValue)", value: years, in: 0...40)
                    Stepper("Месяцев: \(months.wrappedValue)", value: months, in: 0...11)
                    Picker("Платёж", selection: $draft.scheme) {
                        ForEach(LoanScheme.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Срок")
                } footer: {
                    Text(draft.scheme.hint)
                }
                .cardRows()
                paymentSection(currency: currency)
                ListSection {
                    Picker("Счёт для платежей", selection: $draft.accountID) {
                        ForEach(book.sortedAccounts()) { Text($0.name).tag($0.id) }
                    }
                    DatePicker("Получен", selection: $draft.start, displayedComponents: .date)
                        .onChange(of: draft.start) { _, start in
                            if !firstPaymentChosen { draft.firstPayment = AppCalendar.current.date(byAdding: .month, value: 1, to: start) ?? start }
                        }
                    DatePicker("Первый платёж", selection: Binding(get: { draft.firstPayment }, set: { draft.firstPayment = $0; firstPaymentChosen = true }),
                               displayedComponents: .date)
                    if loan == nil {
                        Toggle("Зачислить сумму на счёт", isOn: $credit)
                    }
                    Stepper("Уже выплачено платежей: \(draft.handled)", value: Binding(get: { draft.handled },
                            set: { draft.handled = $0; paidChosen = true }), in: 0...max(1, draft.termMonths))
                    Toggle("Напоминать о платежах", isOn: $draft.remind.turningOn(\.loans))
                    Toggle("Списывать автоматически", isOn: $draft.autoPay)
                    TextField("Заметка", text: $draft.note, axis: .vertical)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Платежи до сегодняшнего дня считаются уже выплаченными, в записи они не попадут.")
                        if draft.autoPay {
                            Text("Каждый платёж запишется сам в свой день расходом со счёта. Если приложение не открывали, платежи запишутся при следующем запуске.")
                        } else {
                            Text("Без автосписания платёж нужно подтверждать в «Планах».")
                        }
                        if loan == nil, credit {
                            Text("Сумма кредита придёт на счёт доходом в категории «Долги и займы».")
                        }
                    }
                }
                .cardRows()
                preview(currency: currency)
                ListSection(tr("Цвет")) { ColorChoice(selection: $draft.color) }.cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(loan == nil ? tr("Новый кредит") : tr("Кредит")) {
                Button("Отмена") { leaving.cancel(entry) { close() } }
            } confirm: {
                Button("Сохранить", action: save).keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .leaveGuard($leaving, entry: entry, isNew: loan == nil) { close() }
            .onFirstAppear {
                if let loan {
                    draft = loan
                    amountText = Money.editable(loan.principal)
                    rate = rateText(loan.annualRate)
                    firstPaymentChosen = true
                    paidChosen = true
                    if let custom = loan.customPayment {
                        paymentEdited = true
                        paymentText = Money.editable(custom)
                    } else {
                        refreshPayment()
                    }
                } else {
                    if let first = book.sortedAccounts().first { draft.accountID = first.id }
                    draft.firstPayment = AppCalendar.current.date(byAdding: .month, value: 1, to: draft.start) ?? draft.start
                    draft.color = book.allLoans.count
                    draft.handled = pastCount
                }
                leaving.open(with: entry)
            }
            .onChange(of: draft.firstPayment) { if !paidChosen { draft.handled = pastCount }; refreshPayment() }
            .onChange(of: draft.termMonths) { if !paidChosen { draft.handled = pastCount }; refreshPayment() }
            .onChange(of: draft.scheme) { refreshPayment() }
            .onChange(of: amountText) { refreshPayment() }
            .onChange(of: rate) { refreshPayment() }
            .alert(tr("Проверьте кредит"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    /// The monthly payment: worked out from the terms, and editable to the one the bank takes.
    @ViewBuilder private func paymentSection(currency: String) -> some View {
        if let calculated {
            ListSection {
                if draft.scheme == .annuity {
                    HStack {
                        Text("Платёж в месяц")
                        TextField("", text: Binding(get: { paymentText }, set: { paymentText = $0; paymentEdited = true }), prompt: Text("0"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .fontWeight(.semibold)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .amountOnly($paymentText)
                        Text(CurrencyCatalog.symbol(currency)).foregroundStyle(Palette.note)
                    }
                    if custom != nil {
                        HStack {
                            Text("По расчёту: \(Money.format(calculated, currency))").font(.app(.footnote)).foregroundStyle(Palette.note)
                            Spacer()
                            Button("Вернуть расчётный") { paymentEdited = false; refreshPayment() }.font(.app(.footnote))
                        }
                    }
                } else {
                    HStack {
                        Text("Первый платёж")
                        Spacer()
                        Text(Money.format(calculated, currency)).fontWeight(.semibold).monospacedDigit()
                    }
                }
            } footer: {
                Text(draft.scheme == .annuity
                     ? "Посчитан по сумме, ставке и сроку. Если банк берёт другую сумму, впишите её: график пересчитается от неё."
                     : "При дифференцированном платеже сумма меняется каждый месяц, весь график показан в карточке кредита.")
            }
            .cardRows()
        }
    }

    /// What the terms add up to, before saving.
    @ViewBuilder private func preview(currency: String) -> some View {
        if let principal = Money.parse(amountText), principal > 0, let annual = parseRate(rate) ?? (rate.isEmpty ? 0 : nil) {
            let schedule = LoanMath.schedule(principal: principal, annualRate: annual, termMonths: draft.termMonths,
                                             scheme: draft.scheme, firstPayment: draft.firstPayment, fixedPayment: custom)
            if let first = schedule.first, let last = schedule.last {
                let total = schedule.reduce(Minor(0)) { $0 + $1.payment }
                ListSection(tr("Расчёт")) {
                    if draft.scheme == .annuity {
                        AmountLine(title: tr("Платёж в месяц"), amount: Money.double(first.payment))
                    } else {
                        AmountLine(title: tr("Первый платёж"), amount: Money.double(first.payment))
                        AmountLine(title: tr("Последний платёж"), amount: Money.double(last.payment))
                    }
                    AmountLine(title: tr("Всего выплатите"), amount: Money.double(total))
                    AmountLine(title: tr("Переплата"), amount: Money.double(total - principal), tint: Palette.expense)
                }
                .cardRows()
            }
        }
    }

    private func save() {
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { problem = tr("Введите название кредита."); return }
        guard let principal = Money.parse(amountText), principal > 0 else { problem = tr("Введите сумму кредита больше нуля."); return }
        guard let annual = parseRate(rate) ?? (rate.isEmpty ? 0 : nil) else { problem = tr("Ставка должна быть числом от 0 до 1000."); return }
        guard draft.termMonths >= 1 else { problem = tr("Укажите срок кредита."); return }
        guard store.book.account(draft.accountID) != nil else { problem = tr("Выберите счёт."); return }
        // A payment under the first month's interest would never repay the loan.
        if let custom, Decimal(custom) <= Decimal(principal) * annual / 100 / 12 {
            problem = tr("Платёж меньше процентов за первый месяц: так кредит не погасится.")
            return
        }
        var result = draft
        // Payments made by themselves while the form was open stay made.
        if let loan, let current = store.book.loan(loan.id) {
            if result.handled == loan.handled { result.handled = current.handled }
            result.extras = current.extras
        }
        result.customPayment = custom
        result.name = name
        result.principal = principal
        result.annualRate = annual
        result.lender = result.lender.trimmingCharacters(in: .whitespaces)
        // A shorter term than the payments already made would leave nothing to pay.
        result.handled = min(result.handled, result.termMonths)
        store.save(result, creditToAccount: loan == nil && credit)
        close()
    }
}
