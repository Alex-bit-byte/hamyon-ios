import SwiftUI

/// New or existing record: type, amount on the keypad, accounts, category, date and the details.
struct RecordForm: View {
    let request: RecordEditorRequest
    @Environment(Store.self) var store
    @Environment(Router.self) var router
    let close = SheetCloser()

    @State var draft: Record
    @State var amountText: String
    @State var toAmountText: String
    @State private var keypadShown: Bool
    @State private var showingDetails: Bool
    @State private var confirmingDelete = false
    /// The question before leaving with something typed.
    @State private var leaving = false
    /// What the form held when it opened, with a template or a shopping list already filled in.
    @State private var opened: Entry?
    /// The step-by-step entry went on from the amount: from here on closing asks.
    @State var pastAmount = false
    @State var problem: String?
    /// The currency the money was paid in, when it is not the account's. Nil means the account's currency.
    @State var paidCurrency: String?
    /// What actually left the account for a payment in another currency, when the bank's rate differs from the app's.
    @State var debitedText: String
    /// Photo files saved while this form was open: a cancelled form removes them again.
    @State var addedPhotos: [String] = []
    /// The photos the record had when the form opened.
    @State private var originalPhotos: [String]
    @State var viewingPhoto: PhotoViewing?
    @State var takingPhoto = false
    @State var paywall: PlusFeature?

    init(request: RecordEditorRequest) {
        self.request = request
        let base = request.existing ?? Record(type: request.type, amount: 0, accountID: request.accountID ?? UUID(), date: .now)
        _draft = State(initialValue: base)
        _amountText = State(initialValue: request.existing == nil && request.amount != nil
                            ? Money.editable(request.amount ?? 0) : Money.editable(base.originalAmount ?? base.amount))
        _paidCurrency = State(initialValue: base.originalAmount == nil ? nil : base.originalCurrency)
        _debitedText = State(initialValue: base.originalAmount == nil ? "" : Money.editable(base.amount))
        _toAmountText = State(initialValue: base.toAmount.map { Money.editable($0) } ?? "")
        _originalPhotos = State(initialValue: base.photoNames)
        _keypadShown = State(initialValue: request.existing == nil)
        _showingDetails = State(initialValue: request.existing.map { !$0.note.isEmpty || !$0.payee.isEmpty || !$0.labelIDs.isEmpty } ?? false)
    }

    var book: Book { store.book }
    var isNew: Bool { request.existing == nil }
    var accounts: [Account] {
        var list = book.sortedAccounts()
        // An archived account still shows when the record already uses it.
        for id in [draft.accountID, draft.toAccountID].compactMap({ $0 }) where !list.contains(where: { $0.id == id }) {
            if let account = book.account(id) { list.append(account) }
        }
        return list
    }
    var fromCurrency: String { book.currency(of: draft.accountID) }
    var toCurrency: String { book.currency(of: draft.toAccountID) }
    var crossCurrency: Bool { draft.type == .transfer && draft.toAccountID != nil && fromCurrency != toCurrency }
    /// The currency the amount is typed in.
    var typedCurrency: String { draft.type == .transfer ? fromCurrency : (paidCurrency ?? fromCurrency) }
    var paidInOtherCurrency: Bool { typedCurrency != fromCurrency }

    /// A new record is entered step by step; editing keeps the one form.
    private var stepByStep: Bool {
        #if os(iOS)
        isNew
        #else
        false
        #endif
    }

    /// All that can be typed or chosen here.
    private struct Entry: Equatable {
        var record: Record
        var amount, debited, arrived: Minor
        var currency: String?
    }

    private var entry: Entry {
        Entry(record: draft, amount: Money.parse(amountText) ?? 0, debited: Money.parse(debitedText) ?? 0,
              arrived: Money.parse(toAmountText) ?? 0, currency: paidCurrency)
    }

    /// Something was typed or chosen since the form opened. The type alone of a new record is not worth a question,
    /// and neither is the amount while the first step is open.
    private var dirty: Bool {
        guard var before = opened else { return false }
        let now = entry
        if isNew { before.record.type = now.record.type }
        if stepByStep, !pastAmount {
            before.amount = now.amount
            before.debited = now.debited
            before.arrived = now.arrived
            before.currency = now.currency
        }
        return before != now || !addedPhotos.isEmpty
    }

    /// The cancel button: asks first when something would be lost.
    func cancel() {
        if dirty { leaving = true } else { leave() }
    }

    private func leave() {
        discardNewPhotos()
        close()
    }

    var body: some View {
        FormChrome {
            Group {
                if stepByStep { RecordSteps(form: self) } else { classicForm }
            }
            .photoCovers(viewing: $viewingPhoto, camera: $takingPhoto) { data in
                guard draft.photoNames.count < Record.maxPhotos else { return }
                guard !PhotoStore.isFull else {
                    if !Entitlements.shared.isPlus { paywall = .photos }
                    return
                }
                guard let name = PhotoStore.save(data) else { return }
                draft.photos = draft.photoNames + [name]
                addedPhotos.append(name)
            }
            .paywall($paywall)
            .leaveGuard(dirty: dirty, asking: $leaving,
                        message: isNew ? tr("Введённое пропадёт.") : tr("Изменения не сохранятся."), leave: leave)
            .onFirstAppear {
                prepare()
                opened = entry
            }
            .onChange(of: draft.type) { _, type in
                // A category of the other kind does not fit any more.
                if let category = book.category(draft.categoryID), category.kind != (type == .income ? .income : .expense) {
                    draft.categoryID = nil
                }
                if type == .transfer, draft.toAccountID == draft.accountID { draft.toAccountID = nil }
            }
            .onChange(of: draft.accountID) { _, id in
                if draft.toAccountID == id { draft.toAccountID = nil }
            }
            // What left or arrived in the other currency belongs to the amount it was typed for: a new amount
            // or currency is counted at the rate again.
            .onChange(of: [amountText, typedCurrency, fromCurrency]) { debitedText = "" }
            .onChange(of: [amountText, fromCurrency, toCurrency]) { toAmountText = "" }
            .alert(tr("Проверьте запись"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private var classicForm: some View {
            Form {
                ListSection {
                    SegmentedChoice(tr("Тип"), selection: $draft.type, options: RecordType.allCases.map { ($0, $0.title) })
                    // Switching between expense, income and transfer keeps the keypad open.
                    .inputZone()
                    if isNew, !book.templates.isEmpty {
                        Menu {
                            ForEach(book.templates) { template in
                                Button(template.name) { apply(template) }
                            }
                        } label: {
                            Label("Заполнить из шаблона", systemImage: "doc.on.doc")
                        }
                    }
                    AmountInput(title: tr("Сумма"), text: $amountText, tint: draft.type.tint, currency: typedCurrency,
                                keypadShown: $keypadShown)
                    if draft.type != .transfer, book.currencies.count > 1 {
                        currencyRow
                        if paidInOtherCurrency {
                            HStack {
                                Text("Списано со счёта").foregroundStyle(Palette.note)
                                Spacer()
                                TextField("", text: $debitedText, prompt: Text(suggestedDebit))
                                    .amountOnly($debitedText)
                                    .labelsHidden()
                                    .multilineTextAlignment(.trailing)
                                    .font(.app(.title3).weight(.semibold).monospacedDigit())
                                    #if os(iOS)
                                    .keyboardType(.decimalPad)
                                    #endif
                                    .accessibilityLabel("Списано со счёта")
                                Text(CurrencyCatalog.symbol(fromCurrency)).foregroundStyle(Palette.note)
                            }
                        }
                    }
                    if crossCurrency {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Пришло на \(book.account(draft.toAccountID)?.name ?? tr("счёт"))")
                                .font(.app(.subheadline)).foregroundStyle(Palette.note)
                            TextField(suggestedToAmount, text: $toAmountText)
                                .amountOnly($toAmountText)
                                .font(.app(.title2).weight(.bold).monospacedDigit())
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                        }
                    }
                }
                .cardRows()

                ListSection {
                    Picker(selection: $draft.accountID) {
                        ForEach(accounts) { account in
                            Text("\(account.name) · \(CurrencyCatalog.symbol(account.currency))").tag(account.id)
                        }
                    } label: {
                        Label(draft.type == .transfer ? "Со счёта" : "Счёт", systemImage: "wallet.bifold")
                    }
                    if draft.type == .transfer {
                        Picker(selection: Binding(get: { draft.toAccountID }, set: { draft.toAccountID = $0 })) {
                            Text("Выберите").tag(UUID?.none)
                            ForEach(accounts.filter { $0.id != draft.accountID }) { account in
                                Text("\(account.name) · \(CurrencyCatalog.symbol(account.currency))").tag(UUID?.some(account.id))
                            }
                        } label: {
                            Label("На счёт", systemImage: "arrow.right.circle")
                        }
                    } else {
                        PickerLink {
                            CategoryPicker(kind: draft.type == .income ? .income : .expense, selection: $draft.categoryID)
                        } label: {
                            let category = book.category(draft.categoryID)
                            PickerRow(title: tr("Категория"), value: category?.name ?? tr("Выберите"),
                                      icon: category?.icon ?? "square.grid.2x2",
                                      tint: category.map { AppColors.color($0.color) } ?? Palette.accent)
                        }
                    }
                    DatePicker(selection: $draft.date) {
                        Label("Дата", systemImage: "calendar")
                    }
                }
                .cardRows()

                ListSection {
                    DisclosureGroup("Подробности", isExpanded: $showingDetails) {
                        TextField("Получатель или плательщик", text: $draft.payee)
                        TextField("Заметка", text: $draft.note, axis: .vertical)
                        PickerLink {
                            LabelPicker(selection: $draft.labelIDs)
                        } label: {
                            PickerRow(title: tr("Метки"), value: labelSummary, icon: "tag")
                        }
                        Picker("Способ оплаты", selection: $draft.paymentType) {
                            ForEach(PaymentType.allCases) { Text($0.title).tag($0) }
                        }
                        Picker("Статус", selection: $draft.status) {
                            ForEach(RecordStatus.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
                .cardRows()

                ListSection {
                    PhotoAttachments(names: photoNames, viewing: $viewingPhoto, takingPhoto: $takingPhoto,
                                     onAdded: { addedPhotos.append($0) }, onLimit: { paywall = .photos })
                } header: {
                    Text("Фото")
                }
                .cardRows()

                if !isNew {
                    ListSection {
                        Button {
                            if save(closeAfter: false) { store.duplicate(record: draft.id); close() }
                        } label: {
                            Label("Сохранить и создать копию", systemImage: "plus.square.on.square")
                        }
                        Button(role: .destructive) { confirmingDelete = true } label: {
                            Label("Удалить запись", systemImage: "trash").foregroundStyle(Palette.expense)
                        }
                    }
                    .cardRows()
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(isNew ? tr("Новая запись") : tr("Запись")) {
                Button("Отмена") { cancel() }
            } confirm: {
                Button("Сохранить") { save() }
                        .keyboardShortcut(.defaultAction)
            }
            .amountKeypad(text: $amountText, shown: $keypadShown)
            .appDialog(isPresented: $confirmingDelete, title: tr("Удалить запись?"),
                       message: tr("Баланс счёта пересчитается.") + (confirmingDelete ? book.deletionNote(for: [draft.id]) : ""),
                       choices: [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(record: draft.id); close() }])
    }

    /// Which currency the money was paid in; in another currency than the account's, the converted amount shows below.
    private var currencyRow: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(book.currencies) { currency in
                    Button {
                        paidCurrency = currency.code == fromCurrency ? nil : currency.code
                    } label: {
                        if currency.code == typedCurrency {
                            Label("\(currency.code) · \(CurrencyCatalog.name(currency.code))", systemImage: "checkmark")
                        } else {
                            Text("\(currency.code) · \(CurrencyCatalog.name(currency.code))")
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "dollarsign.arrow.circlepath")
                    Text("Валюта: \(typedCurrency)").lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.app(.caption2).weight(.bold))
                }
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Palette.accent.opacity(0.14), in: Capsule())
                .fixedSize()
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel("Валюта суммы: \(CurrencyCatalog.name(typedCurrency))")
            Spacer(minLength: 8)
            if paidInOtherCurrency {
                Text("по курсу приложения, можно исправить ниже")
                    .font(.app(.caption))
                    .foregroundStyle(Palette.note)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    /// The converted amount at the app's rate, shown until the real one is typed.
    var suggestedDebit: String {
        guard let typed = Money.parse(amountText), typed > 0 else { return "0" }
        return Money.editable(book.convert(typed, from: typedCurrency, to: fromCurrency))
    }

    var labelSummary: String {
        let names = draft.labelIDs.compactMap { book.label($0)?.name }
        return names.isEmpty ? tr("Нет") : names.joined(separator: ", ")
    }

    var suggestedToAmount: String {
        guard let amount = Money.parse(amountText) else { return tr("Сумма") }
        let inBase = Money.decimal(amount) * book.rate(fromCurrency)
        let converted = inBase / book.rate(toCurrency)
        return Money.editable(Money.minor(converted))
    }

    private func prepare() {
        if book.account(draft.accountID) == nil, let first = accounts.first { draft.accountID = first.id }
        if let template = request.template { apply(template) }
        // The prices of a list are in the base currency: an account in another one gets the amount converted.
        if request.shoppingID != nil, book.baseCurrency != fromCurrency { paidCurrency = book.baseCurrency }
    }

    func apply(_ template: RecordTemplate) {
        draft.type = template.type
        paidCurrency = nil
        debitedText = ""
        if template.amount > 0 { amountText = Money.editable(template.amount) }
        if let account = template.accountID, book.account(account) != nil { draft.accountID = account }
        draft.toAccountID = book.account(template.toAccountID)?.id
        draft.categoryID = template.categoryID
        draft.payee = template.payee
        draft.note = template.note
        draft.labelIDs = template.labelIDs
        draft.paymentType = template.paymentType
    }

    @discardableResult
    func save(closeAfter: Bool = true) -> Bool {
        guard let amount = Money.parse(amountText), amount > 0 else {
            problem = tr("Введите сумму больше нуля.")
            keypadShown = true
            return false
        }
        guard book.account(draft.accountID) != nil else {
            problem = tr("Выберите счёт.")
            return false
        }
        if draft.type != .transfer, book.category(draft.categoryID) == nil {
            problem = tr("Выберите категорию.")
            return false
        }
        var record = draft
        record.amount = amount
        record.originalAmount = nil
        record.originalCurrency = nil
        if record.type != .transfer, paidInOtherCurrency {
            // The account moves by the converted amount; what was paid is kept for the list.
            let typedDebit = Money.parse(debitedText) ?? 0
            let converted = typedDebit > 0 ? typedDebit : book.convert(amount, from: typedCurrency, to: fromCurrency)
            guard converted > 0 else {
                problem = tr("Сумма слишком мала для пересчёта в валюту счёта.")
                return false
            }
            record.amount = converted
            record.originalAmount = amount
            record.originalCurrency = typedCurrency
        }
        if record.type == .transfer {
            guard let to = record.toAccountID, to != record.accountID, book.account(to) != nil else {
                problem = tr("Выберите счёт, на который переводятся деньги. Он должен отличаться от первого.")
                return false
            }
            if crossCurrency {
                if let typed = Money.parse(toAmountText), typed > 0 {
                    record.toAmount = typed
                } else {
                    record.toAmount = Money.parse(suggestedToAmount)
                }
            } else {
                record.toAmount = nil
            }
        }
        store.save(record)
        // What was bought is written as an expense: it leaves the list so it is not counted twice.
        if let id = request.shoppingID {
            store.update { $0 = $0.updatingShopping(id) { $0.recorded() } }
            router.finishShopping()
        }
        // Photos taken off the record go; the ones added are kept now.
        PhotoStore.delete((originalPhotos + addedPhotos).filter { !record.photoNames.contains($0) })
        originalPhotos = record.photoNames
        addedPhotos = []
        draft = record
        if closeAfter { close() }
        return true
    }

    var photoNames: Binding<[String]> {
        Binding(get: { draft.photoNames }, set: { draft.photos = $0.isEmpty ? nil : $0 })
    }

    /// Cancelling: photos saved in this form that the record never had are removed.
    func discardNewPhotos() {
        PhotoStore.delete(addedPhotos.filter { !originalPhotos.contains($0) })
        addedPhotos = []
    }
}

/// Two levels of categories: the top ones as a grid, a tap on one with subcategories opens them.
struct CategoryPicker: View {
    let kind: CategoryKind
    @Binding var selection: UUID?
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var opened: Category?
    @State private var paywall: PlusFeature?

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 12)]

    var body: some View {
        ScrollView {
            if let opened {
                VStack(alignment: .leading, spacing: 14) {
                    Button { withAnimation { self.opened = nil } } label: {
                        Label("Все категории", systemImage: "chevron.left")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent)
                    LazyVGrid(columns: columns, spacing: 14) {
                        cell(opened, title: tr("Вся категория"))
                        ForEach(store.book.children(of: opened.id).filter { !$0.hidden }) { cell($0, locked: isLocked($0)) }
                    }
                }
                .padding(16)
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(store.book.topCategories(kind).filter { !$0.hidden }) { category in
                        cell(category, opensChildren: !store.book.children(of: category.id).isEmpty)
                    }
                }
                .padding(16)
            }
        }
        .background { AppBackground() }
        .navigationTitle(opened?.name ?? tr("Категория"))
        .inlineTitle()
        .paywall($paywall)
        .onAppear {
            // Open the parent of the current choice, so the chosen subcategory is in view.
            if let current = store.book.category(selection), let parent = store.book.category(current.parentID) { opened = parent }
        }
    }

    /// Subcategories can be made freely but chosen only with the subscription; one already chosen stays.
    private func isLocked(_ category: Category) -> Bool {
        !Entitlements.shared.isPlus && category.parentID != nil && selection != category.id
    }

    private func cell(_ category: Category, title: String? = nil, opensChildren: Bool = false, locked: Bool = false) -> some View {
        Button {
            if locked {
                paywall = .subcategories
            } else if opensChildren {
                withAnimation { opened = category }
            } else {
                selection = category.id
                dismiss()
            }
        } label: {
            VStack(spacing: 8) {
                IconBadge(icon: category.icon, tint: AppColors.color(category.color), size: 54, filled: selection == category.id)
                    .opacity(locked ? 0.5 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if locked {
                            Image(systemName: "lock.fill")
                                .font(.app(.caption2).weight(.bold))
                                .foregroundStyle(.white)
                                .padding(5)
                                .background(Palette.accent, in: Circle())
                                .offset(x: 4, y: 4)
                        }
                    }
                Text(title ?? category.name)
                    .font(.app(.footnote).weight(.medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(height: 36, alignment: .top)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locked ? tr("\(title ?? category.name), по подписке") : (title ?? category.name))
        .accessibilityAddTraits(selection == category.id ? .isSelected : [])
    }
}

/// Labels as a checklist, at most five, with a field to make a new one.
struct LabelPicker: View {
    @Binding var selection: [UUID]
    @Environment(Store.self) private var store
    @State private var newName = ""

    var body: some View {
        Form {
            ListSection {
                let labels = store.book.labels.filter { !$0.archived || selection.contains($0.id) }
                if labels.isEmpty {
                    Text("Меток пока нет. Создайте первую ниже.").foregroundStyle(Palette.note)
                }
                ForEach(labels) { label in
                    Button { toggle(label.id) } label: {
                        HStack {
                            Circle().fill(AppColors.color(label.color)).frame(width: 12, height: 12)
                            Text(label.name).foregroundStyle(.primary)
                            Spacer()
                            if selection.contains(label.id) {
                                Image(systemName: "checkmark").foregroundStyle(Palette.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("К записи можно добавить до \(Record.maxLabels) меток.")
            }
            .cardRows()
            ListSection(tr("Новая метка")) {
                HStack {
                    TextField("Название", text: $newName)
                        .onSubmit(addLabel)
                    Button("Добавить", action: addLabel)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .cardRows()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(tr("Метки"))
        .inlineTitle()
    }

    private func toggle(_ id: UUID) {
        if let index = selection.firstIndex(of: id) {
            selection.remove(at: index)
        } else if selection.count < Record.maxLabels {
            selection.append(id)
        }
    }

    private func addLabel() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let label = RecordLabel(name: name, color: store.book.labels.count)
        store.save(label)
        if selection.count < Record.maxLabels { selection.append(label.id) }
        newName = ""
    }
}
