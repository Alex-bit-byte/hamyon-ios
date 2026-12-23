import SwiftUI

/// A new record step by step, as on Android: the amount, then the category and the account (an income asks
/// the account first), a transfer asks from and to. The date and the details sit on the last step.
/// The state and the saving belong to `RecordForm`, so there is one set of rules.
struct RecordSteps: View {
    let form: RecordForm
    /// A basket of a shopping list brings its amount: the entry starts at the category.
    @State private var index: Int
    @State private var forward = true
    @State private var details = false
    /// A currency picked for this record that the book does not have yet.
    @State private var unknownCurrency: CurrencyEditorRequest?
    @State private var manualRate: CurrencyEditorRequest?
    @State private var waitingFor: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(form: RecordForm) {
        self.form = form
        _index = State(initialValue: form.request.shoppingID != nil && form.request.amount != nil ? 1 : 0)
    }

    private enum Step { case amount, category, from, to }

    private var book: Book { form.book }
    private var type: RecordType { form.draft.type }
    private var steps: [Step] {
        switch type {
        case .expense: [.amount, .category, .from]
        case .income: [.amount, .from, .category]
        case .transfer: [.amount, .from, .to]
        }
    }
    private var step: Step { steps[min(index, steps.count - 1)] }
    private var last: Bool { index >= steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { i in
                    Capsule().fill(i <= index ? Palette.accent : Color.cardStroke).frame(height: 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .accessibilityHidden(true)

            ZStack {
                content
                    .id(index)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading),
                        removal: .move(edge: forward ? .leading : .trailing)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            Button(action: next) {
                PrimaryLabel(title: last ? "Сохранить" : "Далее")
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background { AppBackground() }
        .appDialog(item: $unknownCurrency, title: { "Валюты \($0.code) ещё нет" },
                   message: { _ in "Без курса сумму не пересчитать." },
                   choices: { request in
                       [DialogChoice(title: "С курсом из интернета", icon: "arrow.down.circle", kind: .primary) { addFromInternet(request.code) },
                        DialogChoice(title: "Ввести курс вручную", icon: "pencil", kind: .primary) {
                            waitingFor = request.code
                            manualRate = CurrencyEditorRequest(code: request.code)
                        }]
                   })
        .entryPanel(item: $manualRate, height: 620) { CurrencyForm(code: $0.code).appAppearance() }
        .onChange(of: book.currencies.count) {
            if let code = waitingFor, book.currencies.contains(where: { $0.code == code }) { form.paidCurrency = code }
        }
        // On the first step the switch below says the type; later the title does.
        .navigationTitle(index == 0 ? "" : type.title)
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    if index > 0 { move(to: index - 1) } else { form.discardNewPhotos(); form.close() }
                } label: {
                    if index > 0 { Image(systemName: "chevron.left") } else { Text("Отмена") }
                }
                .accessibilityLabel(index > 0 ? "Назад" : "Отмена")
            }
        }
    }

    private func addFromInternet(_ code: String) {
        Task {
            guard let rate = await ExchangeRates.fetch()?.rate(code, in: book.baseCurrency) else {
                form.problem = "Не удалось взять курс \(code) из интернета. Проверьте связь или введите курс вручную."
                return
            }
            form.store.setRate(code, rate: rate)
            form.paidCurrency = code
        }
    }

    private func move(to new: Int) {
        forward = new > index
        withAnimation(.easeOut(duration: 0.25)) { index = new }
    }

    private func next() {
        switch step {
        case .amount:
            guard (Money.parse(form.amountText) ?? 0) > 0 else { form.problem = "Введите сумму больше нуля."; return }
        case .category:
            guard book.category(form.draft.categoryID) != nil else { form.problem = "Выберите категорию."; return }
        case .from:
            guard book.account(form.draft.accountID) != nil else { form.problem = "Выберите счёт."; return }
        case .to: break
        }
        if last { _ = form.save() } else { move(to: index + 1) }
    }

    @ViewBuilder private var content: some View {
        if step == .amount {
            amountStep
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    summary
                    switch step {
                    case .category:
                        question("Категория")
                        CategoryGrid(form: form)
                    case .from:
                        question(type == .income ? "На какой счёт" : "Откуда")
                        accountTiles(selection: form.draft.accountID, blocked: nil) { form.draft.accountID = $0 }
                        debited
                    case .to:
                        question("Куда")
                        accountTiles(selection: form.draft.toAccountID, blocked: form.draft.accountID) { form.draft.toAccountID = $0 }
                        arrived
                    case .amount: EmptyView()
                    }
                    if last { extras }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func question(_ text: String) -> some View {
        Text(text).font(.app(size: 20, weight: .bold)).padding(.horizontal, 4)
    }

    // MARK: Amount

    private var amountStep: some View {
        VStack(spacing: 8) {
            Picker("Тип", selection: form.$draft.type) {
                ForEach(RecordType.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            VStack(spacing: 14) {
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(form.amountText.isEmpty ? "0" : form.amountText)
                        .font(.app(size: form.amountText.count > 9 ? 40 : 58, weight: .bold).monospacedDigit())
                        .foregroundStyle(form.amountText.isEmpty ? Palette.mute : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(CurrencyCatalog.symbol(form.typedCurrency)).font(.app(size: 22)).foregroundStyle(Palette.mute)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Сумма")
                HStack(spacing: 8) {
                    if type != .transfer {
                        Menu {
                            ForEach(book.currencies) { currency in
                                Button("\(currency.code) · \(CurrencyCatalog.name(currency.code))") {
                                    form.paidCurrency = currency.code == form.fromCurrency ? nil : currency.code
                                }
                            }
                            Menu("Другая валюта") {
                                ForEach(CurrencyCatalog.all.filter { entry in !book.currencies.contains { $0.code == entry.code } }) { entry in
                                    Button("\(entry.code) · \(entry.name)") { unknownCurrency = CurrencyEditorRequest(code: entry.code) }
                                }
                            }
                        } label: { chip(form.typedCurrency) }
                    }
                    if !book.templates.isEmpty {
                        Menu {
                            ForEach(book.templates) { template in
                                Button(template.name) { form.apply(template) }
                            }
                        } label: { chip("Заполнить из шаблона") }
                    }
                }
                Spacer(minLength: 0)
            }
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [",", "0", "⌫"]], id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { key($0) }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .sensoryFeedback(.selection, trigger: form.amountText)
    }

    private func chip(_ title: String) -> some View {
        Text(title)
            .font(.app(size: 13, weight: .semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.cardStroke) }
    }

    private func key(_ symbol: String) -> some View {
        Button {
            var text = form.amountText
            if symbol == "⌫" {
                if !text.isEmpty { text.removeLast() }
            } else if text == "0", symbol != "," {
                text = symbol
            } else {
                text += symbol
            }
            form.amountText = Money.sanitize(text)
        } label: {
            Group {
                if symbol == "⌫" { Image(systemName: "delete.left") } else { Text(symbol) }
            }
            .font(.app(size: 24, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol == "⌫" ? "Стереть" : symbol)
    }

    // MARK: Choices

    /// What is chosen already: the amount and the choice of the step before.
    private var summary: some View {
        HStack(spacing: 8) {
            Text(Money.format(Money.parse(form.amountText) ?? 0, form.typedCurrency))
                .font(.app(size: 18, weight: .bold))
            Spacer()
            if type == .expense, step == .from, let category = book.category(form.draft.categoryID) {
                IconBadge(icon: category.icon, tint: AppColors.color(category.color), size: 26)
                Text(category.name).foregroundStyle(.secondary).lineLimit(1)
            }
            if (type == .income && step == .category) || (type == .transfer && step == .to),
               let account = book.account(form.draft.accountID) {
                IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 26)
                Text(account.name + (type == .transfer ? " →" : "")).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func accountTiles(selection: UUID?, blocked: UUID?, pick: @escaping (UUID) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
            ForEach(form.accounts) { account in
                let on = account.id == selection
                let balance = book.balance(of: account.id)
                Button { pick(account.id) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 30)
                            Text(account.name).font(.app(size: 13, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Text(Money.format(balance, account.currency))
                            .font(.app(size: 17, weight: .bold).monospacedDigit())
                            .foregroundStyle(balance < 0 ? Palette.expense : .primary)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(on ? Palette.accent.opacity(0.16) : Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? Palette.accent : .clear, lineWidth: 2) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(account.id == blocked)
                .opacity(account.id == blocked ? 0.35 : 1)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var debited: some View {
        if type != .transfer, form.paidInOtherCurrency {
            field("Списано со счёта, \(CurrencyCatalog.symbol(form.fromCurrency))", text: form.$debitedText, prompt: form.suggestedDebit)
        }
    }

    @ViewBuilder private var arrived: some View {
        if form.crossCurrency {
            field("Пришло на «\(book.account(form.draft.toAccountID)?.name ?? "счёт")», \(CurrencyCatalog.symbol(form.toCurrency))",
                  text: form.$toAmountText, prompt: form.suggestedToAmount)
        }
    }

    private func field(_ title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.app(.caption)).foregroundStyle(.secondary)
            TextField("", text: text, prompt: Text(prompt))
                .amountOnly(text)
                .font(.app(size: 20, weight: .bold).monospacedDigit())
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .accessibilityLabel(title)
        }
        .card(padding: 14)
    }

    // MARK: Date and details

    private var extras: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 12) {
                DatePicker(selection: form.$draft.date) { Label("Дата", systemImage: "calendar") }
                Button { withAnimation { details.toggle() } } label: {
                    HStack {
                        Text("Подробности")
                        Spacer()
                        Image(systemName: details ? "chevron.up" : "chevron.down").foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if details {
                    Divider()
                    TextField("Получатель или плательщик", text: form.$draft.payee)
                    TextField("Заметка", text: form.$draft.note, axis: .vertical)
                    PickerLink {
                        LabelPicker(selection: form.$draft.labelIDs)
                    } label: {
                        PickerRow(title: "Метки", value: form.labelSummary, icon: "tag")
                    }
                    HStack {
                        Text("Способ оплаты")
                        Spacer()
                        Picker("Способ оплаты", selection: form.$draft.paymentType) {
                            ForEach(PaymentType.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden()
                    }
                    HStack {
                        Text("Статус")
                        Spacer()
                        Picker("Статус", selection: form.$draft.status) {
                            ForEach(RecordStatus.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden()
                    }
                }
            }
            .card(padding: 14)
            if details {
                VStack(alignment: .leading, spacing: 8) {
                    PhotoAttachments(names: form.photoNames, viewing: form.$viewingPhoto, takingPhoto: form.$takingPhoto,
                                     onAdded: { form.addedPhotos.append($0) }, onLimit: { form.paywall = .photos })
                }
                .card(padding: 14)
            }
        }
    }
}

/// Categories three in a row; a chosen one with subcategories shows them under the grid.
private struct CategoryGrid: View {
    let form: RecordForm

    var body: some View {
        let book = form.book
        let kind: CategoryKind = form.draft.type == .income ? .income : .expense
        let selected = book.category(form.draft.categoryID)
        let parentID = selected?.parentID ?? selected?.id
        let top = book.topCategories(kind).filter { !$0.hidden }
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(top) { category in
                    tile(category, on: category.id == parentID)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 8) {
            // Above the grid, so it is in sight as soon as the category is tapped.
            if let parent = top.first(where: { $0.id == parentID }) {
                let children = book.children(of: parent.id).filter { !$0.hidden }
                if !children.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            chip(parent, title: "Вся категория")
                            ForEach(children) { chip($0, title: $0.name) }
                        }
                    }
                }
            }
        }
    }

    private func tile(_ category: Category, on: Bool) -> some View {
        Button { form.draft.categoryID = category.id } label: {
            VStack(spacing: 5) {
                IconBadge(icon: category.icon, tint: AppColors.color(category.color), size: 44)
                Text(category.name)
                    .font(.app(size: 12, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .padding(.horizontal, 4)
            .background(on ? Palette.accent.opacity(0.16) : Color.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(on ? Palette.accent : .clear, lineWidth: 2) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func chip(_ category: Category, title: String) -> some View {
        let on = form.draft.categoryID == category.id
        // Subcategories can be made freely but chosen only with the subscription.
        let locked = !Entitlements.shared.isPlus && category.parentID != nil && !on
        return Button {
            if locked { form.paywall = .subcategories } else { form.draft.categoryID = category.id }
        } label: {
            HStack(spacing: 4) {
                Text(title).font(.app(size: 13)).foregroundStyle(on ? Palette.accent : .primary)
                if locked { Image(systemName: "lock.fill").font(.app(.caption2)).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(on ? Palette.accent.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Palette.accent : Color.cardStroke) }
        }
        .buttonStyle(.plain)
    }
}
