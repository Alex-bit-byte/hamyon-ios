import SwiftUI
import UniformTypeIdentifiers

struct AboutView: View {
    @Environment(Router.self) private var router

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        List {
            ListSection {
                AmountLineText(title: tr("Версия"), value: version)
                AmountLineText(title: tr("Данные"), value: CloudSync.shared.place)
                AmountLineText(title: tr("Аккаунт и реклама"), value: tr("не нужны"))
            } footer: {
                Text("Hamyon ведёт учёт личных финансов без подключения к банкам. Резервную копию можно сохранить в Настройки → Данные.")
            }
            .cardRows()
            if let release = AppUpdate.shared.release {
                ListSection {
                    Link(destination: release.page) { Label("Обновить до версии \(release.version)", systemImage: "arrow.down.app.fill") }
                }
                .foregroundStyle(Palette.accent)
                .cardRows()
            }
            ListSection {
                Button {
                    router.resetToHome()
                    Guide.shared.begin(hurried: true)
                } label: { Label("Показать гид снова", systemImage: "graduationcap.fill") }
                    .foregroundStyle(Palette.accent)
            }
            .cardRows()
            if let privacy = LegalLinks.privacy, let support = LegalLinks.support {
                ListSection {
                    Link(destination: privacy) { Label("Политика конфиденциальности", systemImage: "hand.raised.fill") }
                    Link(destination: support) { Label("Поддержка", systemImage: "envelope.fill") }
                }
                .foregroundStyle(Palette.accent)
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(tr("О приложении"))
        .inlineTitle()
    }
}

// MARK: - Accounts

struct AccountsManager: View {
    @Environment(Store.self) private var store
    @State private var editing: AccountEditorRequest?
    @State private var paywall: PlusFeature?

    var body: some View {
        let book = store.book
        let active = book.sortedAccounts()
        let archived = book.accounts.filter(\.archived)
        List {
            ListSection {
                ForEach(active) { account in row(account, book: book) }
                    .onMove { from, to in
                        var ids = active.map(\.id)
                        ids.move(fromOffsets: from, toOffset: to)
                        store.moveAccounts(ids)
                    }
            } footer: {
                Text("Перетащите, чтобы поменять порядок на главной.")
            }
            .cardRows()
            if !archived.isEmpty {
                ListSection(tr("Архив")) {
                    ForEach(archived) { account in row(account, book: book) }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(tr("Счета"))
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Entitlements.shared.attempt(.accounts, in: book, paywall: { paywall = $0 }) { editing = AccountEditorRequest(account: nil) } } label: { Label("Новый счёт", systemImage: "plus") }
            }
        }
        .entryPanel(item: $editing, height: 700) { AccountScreen(account: $0.account).appAppearance() }
        .paywall($paywall)
    }

    private func row(_ account: Account, book: Book) -> some View {
        Button { editing = AccountEditorRequest(account: account) } label: {
            HStack(spacing: 12) {
                IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.name).foregroundStyle(.primary)
                    Text(account.kind.title + (account.excludedFromStats ? " · " + tr("вне статистики") : ""))
                        .font(.app(.footnote)).foregroundStyle(Palette.note)
                }
                Spacer()
                MoneyText(amount: book.balance(of: account.id), currency: account.currency)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AccountEditorRequest: Identifiable {
    let id = UUID()
    let account: Account?
}

// MARK: - Categories

struct CategoriesManager: View {
    @Environment(Store.self) private var store
    @State private var kind = CategoryKind.expense
    @State private var editing: CategoryEditorRequest?

    var body: some View {
        let book = store.book
        List {
            ListSection {
                SegmentedChoice(tr("Вид"), selection: $kind, options: CategoryKind.allCases.map { ($0, $0.title) })
            }
            .listRowBackground(Color.clear)
            ForEach(book.topCategories(kind)) { category in
                ListSection {
                    categoryRow(category, isChild: false)
                    ForEach(book.children(of: category.id)) { child in categoryRow(child, isChild: true) }
                    Button { editing = CategoryEditorRequest(category: nil, parent: category, kind: kind) } label: {
                        Label("Подкатегория", systemImage: "plus").font(.app(.subheadline))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent)
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(tr("Категории"))
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editing = CategoryEditorRequest(category: nil, parent: nil, kind: kind) } label: { Label("Новая категория", systemImage: "plus") }
            }
        }
        .entryPanel(item: $editing, height: 720) { CategoryForm(request: $0).appAppearance() }
    }

    private func categoryRow(_ category: Category, isChild: Bool) -> some View {
        Button { editing = CategoryEditorRequest(category: category, parent: nil, kind: category.kind) } label: {
            HStack(spacing: 12) {
                IconBadge(icon: category.icon, tint: AppColors.color(category.color), size: isChild ? 30 : 38)
                Text(category.name)
                    .font(isChild ? .app(.body) : .app(.body).weight(.semibold))
                    .foregroundStyle(category.hidden ? .secondary : .primary)
                Spacer()
                if category.hidden { Image(systemName: "eye.slash").foregroundStyle(.tertiary) }
            }
            .padding(.leading, isChild ? 18 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct CategoryEditorRequest: Identifiable {
    let id = UUID()
    let category: Category?
    let parent: Category?
    let kind: CategoryKind
}

struct CategoryForm: View {
    let request: CategoryEditorRequest
    /// Called with the id of a category that was just made, so a step screen can pick it.
    var onSaved: ((UUID) -> Void)?
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = Category(name: "", icon: "square.grid.2x2.fill", color: 0)
    /// Chosen by hand: the name no longer changes it.
    @State private var iconPicked = false

    private var pickedIcon: Binding<String> {
        Binding(get: { draft.icon }, set: { draft.icon = $0; iconPicked = true })
    }

    /// What a new category has until its name says more.
    private var plainIcon: String { request.parent?.icon ?? "square.grid.2x2.fill" }
    @State private var confirmingDelete = false

    var body: some View {
        FormChrome {
            Form {
                ListSection {
                    HStack(spacing: 12) {
                        IconBadge(icon: draft.icon, tint: AppColors.color(draft.color), size: 44, filled: true)
                        TextField("Название", text: $draft.name)
                    }
                    IconSuggestions(name: draft.name, tint: AppColors.color(draft.color), selection: pickedIcon)
                    if request.category?.parentID == nil, request.parent == nil {
                        Picker("Вид", selection: $draft.kind) {
                            ForEach(CategoryKind.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    Toggle("Скрыть из выбора и графиков", isOn: $draft.hidden)
                }
                .cardRows()
                ListSection(tr("Значок")) { IconChoice(selection: pickedIcon, tint: AppColors.color(draft.color)) }.cardRows()
                ListSection(tr("Цвет")) { ColorChoice(selection: $draft.color) }.cardRows()
                if let category = request.category {
                    ListSection {
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Удалить категорию", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                    }
                    .cardRows()
                    .appDialog(isPresented: $confirmingDelete, title: tr("Удалить «\(category.name)»?"),
                               message: (category.parentID == nil
                                ? tr("Подкатегории удалятся тоже. Записи останутся без категории.")
                                : tr("Записи перейдут в родительскую категорию."))
                                + store.book.budgetsNote(removing: store.book.withChildren(category.id)),
                               choices: [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(category: category.id); close() }])
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(request.category == nil ? (request.parent == nil ? tr("Новая категория") : tr("Новая подкатегория")) : tr("Категория")) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") {
                        var category = draft
                        category.name = category.name.trimmingCharacters(in: .whitespaces)
                        guard !category.name.isEmpty else { return }
                        store.save(category)
                        if request.category == nil { onSaved?(category.id) }
                        close()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            // A new category gets its icon from the name by itself; an existing one only offers.
            .onChange(of: draft.name) { _, name in
                guard request.category == nil, !iconPicked else { return }
                draft.icon = CategoryIcons.best(for: name) ?? plainIcon
            }
            .onFirstAppear {
                if let category = request.category {
                    draft = category
                } else if let parent = request.parent {
                    draft = Category(name: "", parentID: parent.id, kind: parent.kind, icon: plainIcon, color: parent.color)
                } else {
                    draft = Category(name: "", kind: request.kind, icon: plainIcon, color: store.book.categories.count)
                }
            }
        }
    }
}

// MARK: - Labels

struct LabelsManager: View {
    @Environment(Store.self) private var store
    @State private var editing: RecordLabel?
    @State private var newName = ""

    var body: some View {
        let book = store.book
        List {
            ListSection {
                HStack {
                    TextField("Новая метка", text: $newName).onSubmit(add)
                    Button("Добавить", action: add).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                Text("Метки группируют записи поперёк категорий: «Отпуск 2026», «Работа», «Для мамы».")
            }
            .cardRows()
            if !book.labels.isEmpty {
                ListSection {
                    ForEach(book.labels) { label in
                        Button { editing = label } label: {
                            HStack {
                                Circle().fill(AppColors.color(label.color)).frame(width: 14, height: 14)
                                Text(label.name).foregroundStyle(label.archived ? .secondary : .primary)
                                Spacer()
                                Text("\(book.records.filter { $0.labelIDs.contains(label.id) }.count)").foregroundStyle(Palette.note)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(tr("Метки"))
        .inlineTitle()
        .entryPanel(item: $editing, height: 520) { LabelForm(label: $0).appAppearance() }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        store.save(RecordLabel(name: name, color: store.book.labels.count))
        newName = ""
    }
}

struct LabelForm: View {
    let label: RecordLabel
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = RecordLabel(name: "")
    @State private var confirmingDelete = false

    var body: some View {
        FormChrome {
            Form {
                ListSection {
                    TextField("Название", text: $draft.name)
                    Toggle("В архиве (не предлагать)", isOn: $draft.archived)
                }
                .cardRows()
                ListSection(tr("Цвет")) { ColorChoice(selection: $draft.color) }.cardRows()
                ListSection {
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Удалить метку", systemImage: "trash").foregroundStyle(Palette.expense)
                    }
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(tr("Метка")) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") { store.save(draft); close() }
                        .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .appDialog(isPresented: $confirmingDelete, title: tr("Удалить метку «\(label.name)»?"), message: tr("Она снимется со всех записей.") + store.book.budgetsNote(removing: [label.id]),
                       choices: [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(label: label.id); close() }])
            .onAppear { draft = label }
        }
    }
}

// MARK: - Templates

struct TemplatesManager: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var editing: TemplateEditorRequest?

    var body: some View {
        let book = store.book
        List {
            if book.templates.isEmpty {
                ListSection {
                    EmptyHint(title: tr("Шаблонов нет"), message: tr("Шаблон заполняет запись за вас: кофе каждое утро, проезд, обед. Выбирается в форме новой записи."),
                              icon: "doc.on.doc", actionTitle: tr("Создать шаблон")) { editing = TemplateEditorRequest(template: nil) }
                }
                .cardRows()
            } else {
                ListSection {
                    ForEach(book.templates) { template in
                        HStack(spacing: 12) {
                            let category = book.category(template.categoryID)
                            IconBadge(icon: category?.icon ?? template.type.icon, tint: category.map { AppColors.color($0.color) } ?? template.type.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(template.name)
                                Text(category?.name ?? template.type.title).font(.app(.footnote)).foregroundStyle(Palette.note)
                            }
                            Spacer()
                            if template.amount > 0 {
                                MoneyText(amount: template.amount, currency: book.currency(of: template.accountID), type: template.type)
                            }
                            Menu {
                                Button { router.newRecord(template: template) } label: { Label("Записать по шаблону", systemImage: "square.and.pencil") }
                                Button { editing = TemplateEditorRequest(template: template) } label: { Label("Изменить", systemImage: "pencil") }
                                Button(role: .destructive) { store.delete(template: template.id) } label: { Label("Удалить", systemImage: "trash") }
                            } label: {
                                Image(systemName: "ellipsis.circle").font(.app(.title3))
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .fixedSize()
                        }
                    }
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle(tr("Шаблоны"))
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editing = TemplateEditorRequest(template: nil) } label: { Label("Новый шаблон", systemImage: "plus") }
            }
        }
        .entryPanel(item: $editing, height: 720) { TemplateForm(template: $0.template).appAppearance() }
    }
}

struct TemplateEditorRequest: Identifiable {
    let id = UUID()
    let template: RecordTemplate?
}

struct TemplateForm: View {
    let template: RecordTemplate?
    /// Opened from «Частые траты» on Home: only an expense fits there.
    var expenseOnly = false
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = RecordTemplate(name: "")
    @State private var amountText = ""
    @State private var keypadShown = false
    @State private var problem: String?

    var body: some View {
        let book = store.book
        FormChrome {
            Form {
                ListSection {
                    TextField(expenseOnly ? "Название" : "Название шаблона", text: $draft.name)
                    if !expenseOnly {
                        SegmentedChoice(tr("Тип"), selection: $draft.type, options: RecordType.allCases.map { ($0, $0.title) })
                    }
                    AmountInput(title: tr("Сумма (можно оставить пустой)"), text: $amountText, tint: draft.type.tint,
                                currency: book.currency(of: draft.accountID), keypadShown: $keypadShown)
                    Picker("Счёт", selection: Binding(get: { draft.accountID }, set: { draft.accountID = $0 })) {
                        Text("Любой").tag(UUID?.none)
                        ForEach(book.sortedAccounts()) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                    if draft.type == .transfer {
                        Picker("На счёт", selection: Binding(get: { draft.toAccountID }, set: { draft.toAccountID = $0 })) {
                            Text("Выберите").tag(UUID?.none)
                            ForEach(book.sortedAccounts()) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    } else {
                        PickerLink {
                            CategoryPicker(kind: draft.type == .income ? .income : .expense, selection: $draft.categoryID)
                        } label: {
                            let category = book.category(draft.categoryID)
                            PickerRow(title: tr("Категория"), value: category?.name ?? tr("Выберите"), icon: category?.icon ?? "square.grid.2x2",
                                      tint: category.map { AppColors.color($0.color) } ?? Palette.accent)
                        }
                    }
                    TextField("Получатель", text: $draft.payee)
                    TextField("Заметка", text: $draft.note)
                    Picker("Способ оплаты", selection: $draft.paymentType) {
                        ForEach(PaymentType.allCases) { Text($0.title).tag($0) }
                    }
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(expenseOnly ? tr("Частая трата") : template == nil ? tr("Новый шаблон") : tr("Шаблон")) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") {
                        if draft.type != .transfer, store.book.category(draft.categoryID) == nil {
                            problem = tr("Выберите категорию.")
                            return
                        }
                        var saved = draft
                        saved.name = saved.name.trimmingCharacters(in: .whitespaces)
                        saved.amount = Money.parse(amountText) ?? 0
                        store.save(saved)
                        close()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .alert(expenseOnly ? "Проверьте трату" : "Проверьте шаблон", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
            .onFirstAppear {
                if let template { draft = template; amountText = Money.editable(template.amount) }
            }
        }
    }
}

// MARK: - Currencies

struct CurrenciesManager: View {
    @Environment(Store.self) private var store
    @State private var editing: CurrencyEditorRequest?
    @State private var loading = false
    @State private var status: String?

    private func update() {
        guard store.book.currencies.contains(where: { $0.code != store.book.baseCurrency }) else {
            status = tr("Нечего обновлять: добавьте валюту.")
            return
        }
        loading = true
        status = tr("Загружаем курсы…")
        Task {
            defer { loading = false }
            guard let rates = await ExchangeRates.fetch() else {
                status = tr("Не удалось загрузить курсы. Проверьте интернет или введите курс вручную.")
                return
            }
            let result = store.apply(rates)
            status = tr("Обновлено валют: \(result.updated) (курсы на \(rates.date))")
            if !result.missing.isEmpty { status! += "\n" + tr("Источник не знает: \(result.missing.joined(separator: ", ")). Курс остаётся прежним.") }
        }
    }

    var body: some View {
        let book = store.book
        List {
            ListSection {
                HStack {
                    Text("\(book.baseCurrency) · \(CurrencyCatalog.name(book.baseCurrency))").font(.app(.body).weight(.semibold))
                    Spacer()
                    Text("Основная").foregroundStyle(Palette.note)
                }
            } footer: {
                Text("Общий баланс, статистика и бюджеты считаются в основной валюте.")
            }
            .cardRows()
            let others = book.currencies.filter { $0.code != book.baseCurrency }
            ListSection {
                ForEach(others) { currency in
                    Button { editing = CurrencyEditorRequest(code: currency.code) } label: {
                        HStack {
                            Text("\(currency.code) · \(CurrencyCatalog.name(currency.code))").foregroundStyle(.primary)
                            Spacer()
                            Text("1 = \(currency.rate.formatted(.number.precision(.significantDigits(1...6)).locale(Language.shared.locale))) \(CurrencyCatalog.symbol(book.baseCurrency))")
                                .foregroundStyle(Palette.note).monospacedDigit()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Menu {
                    ForEach(CurrencyCatalog.all.filter { code in !book.currencies.contains { $0.code == code.code } }) { entry in
                        Button("\(entry.code) · \(entry.name)") { editing = CurrencyEditorRequest(code: entry.code) }
                    }
                } label: {
                    Label("Добавить валюту", systemImage: "plus")
                }
            } header: {
                Text("Другие валюты")
            } footer: {
                Text("Курс — сколько основной валюты стоит одна единица.")
            }
            .cardRows()
            ListSection {
                Button(action: update) { Label("Обновить курсы из интернета", systemImage: "arrow.clockwise") }
                    .disabled(loading)
                if let status { Text(status).font(.app(.footnote)).foregroundStyle(Palette.note) }
            } footer: {
                Text(ratesNote)
            }
            .cardRows()
        }
        .appListStyle()
        .navigationTitle(tr("Валюты"))
        .inlineTitle()
        .entryPanel(item: $editing, height: 420) { CurrencyForm(code: $0.code).appAppearance() }
    }
}

struct CurrencyEditorRequest: Identifiable {
    let id = UUID()
    let code: String
}

private var ratesNote: String { tr("Курсы рыночные (открытый источник currency-api, обновляется раз в день), не курс вашего банка. Загрузка только по этой кнопке; в запросе нет данных о вас и ваших деньгах. Курс всегда можно поправить вручную.") }

struct CurrencyForm: View {
    let code: String
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var rateText = ""
    @State private var problem: String?
    @FocusState private var rateFocused: Bool
    @State private var confirmingBase = false
    @State private var loading = false
    @State private var status: String?

    private func take() {
        loading = true
        status = tr("Загружаем курсы…")
        Task {
            defer { loading = false }
            guard let rates = await ExchangeRates.fetch() else {
                status = tr("Не удалось загрузить курсы. Проверьте интернет или введите курс вручную.")
                return
            }
            guard let rate = rates.rate(code, in: store.book.baseCurrency) else {
                status = tr("В источнике нет валюты \(code). Введите курс вручную.")
                return
            }
            rateText = rate.formatted(.number.grouping(.never).precision(.significantDigits(1...ExchangeRates.digits)).locale(Language.shared.locale))
            status = tr("Курс на \(rates.date). Нажмите «Сохранить».")
        }
    }

    private var typedRate: Decimal? {
        let normalized = rateText.replacingOccurrences(of: ",", with: ".").filter { !$0.isWhitespace }
        guard let rate = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), rate > 0 else { return nil }
        return rate
    }

    var body: some View {
        let book = store.book
        let used = book.accounts.contains { $0.currency == code }
        FormChrome {
            Form {
                ListSection {
                    HStack {
                        Text("1 \(code) =")
                        TextField("", text: $rateText, prompt: Text("Курс"))
                            .amountOnly($rateText, decimals: 12)
                            .labelsHidden()
                            .focused($rateFocused)
                            .task {
                                try? await Task.sleep(for: .milliseconds(350))
                                rateFocused = true
                            }
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        Text(CurrencyCatalog.symbol(book.baseCurrency))
                    }
                    .font(.app(.title3).weight(.semibold))
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Palette.expense) }
                }
                .cardRows()
                ListSection {
                    Button(action: take) { Label("Взять курс из интернета", systemImage: "arrow.down.circle") }
                        .disabled(loading)
                    if let status { Text(status).font(.app(.footnote)).foregroundStyle(Palette.note) }
                } footer: {
                    Text(ratesNote)
                }
                .cardRows()
                ListSection {
                    Button { confirmingBase = true } label: {
                        Label("Сделать основной валютой", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(typedRate == nil)
                } footer: {
                    Text("Для переезда или смены валюты страны. Общий баланс, статистика, бюджеты и цели будут считаться в \(code) по курсу выше. Записи и счета не меняются.")
                }
                .cardRows()
                if book.currencies.contains(where: { $0.code == code }) {
                    ListSection {
                        Button(role: .destructive) { store.delete(currency: code); close() } label: {
                            Label("Удалить валюту", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                        .disabled(used)
                    } footer: {
                        if used { Text("Валюту используют счета, удалить её нельзя.") }
                    }
                    .cardRows()
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(CurrencyCatalog.name(code)) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") {
                        let normalized = rateText.replacingOccurrences(of: ",", with: ".").filter { !$0.isWhitespace }
                        guard let rate = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), rate > 0 else {
                            problem = tr("Введите курс больше нуля, например 10,95.")
                            return
                        }
                        store.setRate(code, rate: rate)
                        close()
                    }
                    .keyboardShortcut(.defaultAction)
            }
            .appDialog(isPresented: $confirmingBase, title: tr("Основная валюта — \(code)?"),
                       message: tr("Лимиты бюджетов и суммы целей пересчитаются по курсу 1 \(code) = \(rateText) \(CurrencyCatalog.symbol(book.baseCurrency)). Вернуть можно так же, через другую валюту."),
                       choices: [DialogChoice(title: tr("Сделать основной"), icon: "arrow.triangle.2.circlepath", kind: .primary) {
                           guard let rate = typedRate else { return }
                           store.setRate(code, rate: rate)
                           store.changeBaseCurrency(to: code)
                           close()
                       }])
            .onAppear {
                if let rate = book.currencies.first(where: { $0.code == code })?.rate {
                    rateText = rate.formatted(.number.grouping(.never).precision(.significantDigits(1...ExchangeRates.digits)).locale(Language.shared.locale))
                }
            }
        }
    }
}

// MARK: - Data

struct DataManager: View {
    @Environment(Store.self) private var store
    @State private var exportingBackup = false
    @State private var exportingCSV = false
    @State private var importing = false
    @State private var confirmingRestore: Data?
    @State private var resetting = false
    @State private var choosingMonth = false
    @State private var confirmingPhotoDelete = false
    @State private var snapshots: [Store.Snapshot] = []
    @State private var photoBytes = 0
    @State private var monthToErase: Date?
    @State private var message: String?
    @State private var backup = BackupDocument(data: Data())
    @State private var csv = CSVDocument(text: "")
    @State private var paywall: PlusFeature?

    var body: some View {
        let book = store.book
        List {
            ListSection {
                AmountLineText(title: tr("Записей"), value: "\(book.records.count)")
                AmountLineText(title: tr("Счетов"), value: "\(book.accounts.count)")
                AmountLineText(title: tr("Хранятся"), value: CloudSync.shared.place)
            }
            .cardRows()
            ListSection {
                Button {
                    do {
                        backup = BackupDocument(data: try store.backupData())
                        exportingBackup = true
                    } catch {
                        message = tr("Не удалось собрать копию: \(error.localizedDescription)")
                    }
                } label: { Label("Сохранить резервную копию…", systemImage: "square.and.arrow.down") }
                Button { importing = true } label: { Label("Загрузить копию…", systemImage: "square.and.arrow.up") }
            } header: {
                Text("Резервная копия")
            } footer: {
                Text("Копия — один файл JSON со всеми данными. Через него можно перенести данные между Mac и iPhone.")
            }
            .cardRows()
            if !snapshots.isEmpty {
                ListSection {
                    ForEach(snapshots) { snapshot in
                        Button {
                            if let data = try? Data(contentsOf: snapshot.url), (try? Store.decode(data)) != nil {
                                confirmingRestore = data
                            } else {
                                message = tr("Эту копию не удалось прочитать.")
                            }
                        } label: {
                            HStack {
                                Text(snapshot.date.formatted(.dateTime.day().month(.wide).hour().minute().locale(Language.shared.locale)))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(ByteCountFormatter.string(fromByteCount: Int64(snapshot.bytes), countStyle: .file))
                                    .foregroundStyle(Palette.note)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Страховочные копии")
                } footer: {
                    Text("Hamyon сам откладывает копию данных раз в день и перед сбросом или загрузкой копии. Хранятся последние \(Store.snapshotLimit). Нажмите на копию, чтобы вернуться к ней. Фото в копии не входят.")
                }
                .cardRows()
            }
            ListSection {
                Button {
                    if Entitlements.shared.isPlus {
                        csv = CSVDocument(text: CSVExport.records(book))
                        exportingCSV = true
                    } else {
                        paywall = .csv
                    }
                } label: { Label("Выгрузить записи в CSV…", systemImage: Entitlements.shared.isPlus ? "tablecells" : "lock.fill") }
            } footer: {
                Text("Таблица для Numbers или Excel: дата, тип, сумма, валюта, счёт, категория, получатель, заметка, метки.")
            }
            .cardRows()
            if photoBytes > 0 {
                ListSection {
                    AmountLineText(title: tr("Занимают"), value: tr("\(photoBytes / 1_048_576) МБ из \(Entitlements.shared.photoLimitBytes / 1_048_576)"))
                    Button(role: .destructive) { confirmingPhotoDelete = true } label: { Label("Удалить все фото…", systemImage: "photo.badge.minus") }
                } header: {
                    Text("Фото")
                } footer: {
                    Text("Фото не входят в резервную копию. К записи — до \(Record.maxPhotos) фото.")
                }
                .cardRows()
            }
            ListSection {
                Button(role: .destructive) { resetting = true } label: { Label("Сброс данных…", systemImage: "trash") }
            } footer: {
                Text("Можно стереть всё или только записи одного месяца. Сначала лучше сохранить резервную копию.")
            }
            .cardRows()
        }
        .appListStyle()
        .navigationTitle(tr("Данные"))
        .inlineTitle()
        .paywall($paywall)
        .fileExporter(isPresented: $exportingBackup, document: backup, contentType: .json,
                      defaultFilename: "Hamyon \(Date.now.formatted(.iso8601.year().month().day()))") { result in
            if case .failure(let error) = result { message = tr("Не удалось сохранить: \(error.localizedDescription)") }
        }
        .fileExporter(isPresented: $exportingCSV, document: csv, contentType: .commaSeparatedText,
                      defaultFilename: tr("Hamyon записи \(Date.now.formatted(.iso8601.year().month().day()))")) { result in
            if case .failure(let error) = result { message = tr("Не удалось сохранить: \(error.localizedDescription)") }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                _ = try Store.decode(data)
                confirmingRestore = data
            } catch {
                message = tr("Файл не похож на копию Hamyon: \(error.localizedDescription)")
            }
        }
        .appDialog(isPresented: Binding(get: { confirmingRestore != nil }, set: { if !$0 { confirmingRestore = nil } }),
                   title: tr("Заменить данные копией?"),
                   message: tr("Всё, что сейчас в приложении, заменится данными из файла.") + CloudSync.shared.everywhereNote,
                   choices: [DialogChoice(title: tr("Заменить"), icon: "arrow.triangle.2.circlepath") { [confirmingRestore] in
                       guard let data = confirmingRestore else { return }
                       do { try store.restore(from: data); message = tr("Копия загружена.") } catch { message = tr("Не удалось загрузить: \(error.localizedDescription)") }
                   }])
        .appDialog(isPresented: $confirmingPhotoDelete,
                   title: tr("Удалить все фото?"),
                   message: tr("Фото пропадут из всех записей. Это нельзя отменить."),
                   choices: [DialogChoice(title: tr("Удалить фото"), icon: "trash") { store.deleteAllPhotos(); photoBytes = 0 }])
        .onAppear { photoBytes = PhotoStore.totalBytes(); snapshots = store.snapshots() }
        .onChange(of: book) { snapshots = store.snapshots() }
        .appDialog(isPresented: $resetting,
                   title: tr("Сброс данных"),
                   message: tr("«Стереть всё» удалит счета, записи, бюджеты, цели и долги, и приложение начнётся с самого начала. Это нельзя отменить.") + CloudSync.shared.everywhereNote,
                   choices: resetChoices(book))
        .entryPanel(isPresented: $choosingMonth, height: 560) {
            MonthPickerForm { monthToErase = $0 }.appAppearance()
        }
        .appDialog(isPresented: Binding(get: { monthToErase != nil }, set: { if !$0 { monthToErase = nil } }),
                   title: tr("Стереть записи за \(monthToErase.map { Self.monthTitle($0) } ?? "")?"),
                   message: tr("Удалятся только записи этого месяца. Счета и остальное останется.") + eraseNote(book),
                   choices: [DialogChoice(title: tr("Стереть записи"), icon: "trash") { [monthToErase] in
                       guard let month = monthToErase else { return }
                       let count = store.eraseRecords(inMonthOf: month)
                       message = tr("Удалено записей: \(count).")
                   }])
        .alert(tr("Данные"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(tr("Понятно"), role: .cancel) {}
        } message: { Text(message ?? "") }
    }
}

extension DataManager {
    static func monthTitle(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year().locale(Language.shared.locale))
    }


    /// Goals, debts and loans that change when the chosen month is erased.
    fileprivate func eraseNote(_ book: Book) -> String {
        guard let month = monthToErase, let range = AppCalendar.current.dateInterval(of: .month, for: month) else { return "" }
        return book.deletionNote(for: Set(book.records.filter { range.contains($0.date) }.map(\.id)))
    }

    fileprivate func resetChoices(_ book: Book) -> [DialogChoice] {
        var choices: [DialogChoice] = []
        if !book.records.isEmpty {
            choices.append(DialogChoice(title: tr("Выбрать месяц…"), icon: "calendar", kind: .primary) { choosingMonth = true })
        }
        // This menu is the confirmation: a second one had the same button in the same place and looked like a missed tap.
        choices.append(DialogChoice(title: tr("Стереть всё"), icon: "trash") { store.eraseAll(); AppTheme.shared.reset(); ReminderSettings.shared.reset() })
        return choices
    }
}

/// Every month that has records, newest first; a tap picks one.
struct MonthPickerForm: View {
    @Environment(Store.self) private var store
    let onPick: (Date) -> Void
    private let close = SheetCloser()

    var body: some View {
        let calendar = AppCalendar.current
        let counts = Dictionary(grouping: store.book.records) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
        let months = counts.keys.sorted(by: >)
        FormChrome {
            Form {
                ListSection {
                    ForEach(months, id: \.self) { month in
                        Button { onPick(month); close() } label: {
                            HStack {
                                Text(DataManager.monthTitle(month).prefix(1).uppercased() + DataManager.monthTitle(month).dropFirst()).foregroundStyle(.primary)
                                Spacer()
                                Text("\(counts[month]?.count ?? 0)").foregroundStyle(Palette.note).monospacedDigit()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Месяц и число записей в нём")
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(tr("Какой месяц стереть")) {
                Button("Закрыть") { close() }
            } confirm: {
                EmptyView()
            }
        }
    }
}

struct AmountLineText: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title).foregroundStyle(Palette.note)
            Spacer()
            Text(value)
        }
    }
}

struct CSVDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        // A byte order mark so Excel opens Cyrillic text correctly.
        FileWrapper(regularFileWithContents: Data("\u{FEFF}".utf8) + Data(text.utf8))
    }
}

// MARK: - Reminders

/// Which reminders arrive, and whether the system lets them through.
struct RemindersForm: View {
    @Environment(Store.self) private var store
    @State private var allowed: Bool?

    /// The system asks its question only when at least one kind is on.
    private func check() async {
        let settings = ReminderSettings.shared
        if settings.payments || settings.debts || settings.budgets || settings.loans { _ = await Notifier.shared.authorized() }
        allowed = await !Notifier.shared.isForbidden()
    }

    var body: some View {
        @Bindable var settings = ReminderSettings.shared
        Form {
            ListSection {
                Toggle("Плановые платежи: накануне в 10:00 и в день в 9:00", isOn: $settings.payments)
                Toggle("Сроки долгов: накануне и в день", isOn: $settings.debts)
                Toggle("Платежи по кредитам: накануне и в день", isOn: $settings.loans)
                Toggle("Бюджеты: при достижении порога и при перерасходе", isOn: $settings.budgets)
            } footer: {
                Text("Напоминания приходят от самого устройства, интернет и аккаунт не нужны. У каждого платежа напоминание можно выключить в его форме.")
            }
            .cardRows()
            if allowed == false {
                ListSection {
                    Label("Уведомления для Hamyon запрещены в настройках системы. Разрешите их, чтобы напоминания приходили.",
                          systemImage: "bell.slash")
                        .foregroundStyle(Palette.expense)
                }
                .cardRows()
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(tr("Напоминания"))
        .inlineTitle()
        .task { await check() }
        .onChange(of: [settings.payments, settings.debts, settings.budgets, settings.loans]) {
            Task {
                await check()
                await Notifier.shared.reschedule(store.book)
            }
        }
    }
}
