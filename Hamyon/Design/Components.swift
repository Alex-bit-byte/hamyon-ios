import SwiftUI

/// The colours accounts, categories, labels and goals can take: the same muted tones as the rest of the app.
enum AppColors {
    static let all: [Color] = [
        Color(light: 0x3E9A6B, dark: 0x3E9A6B), // green
        Color(light: 0xCD7B35, dark: 0xCD7B35), // orange
        Color(light: 0x3B7DD8, dark: 0x3B7DD8), // blue
        Color(light: 0x8A66C9, dark: 0x8A66C9), // purple
        Color(light: 0xC48A1E, dark: 0xC48A1E), // sand
        Color(light: 0xD9604E, dark: 0xD9604E), // red
        Color(light: 0x2FA3A0, dark: 0x2FA3A0), // teal
        Color(light: 0xCE5C86, dark: 0xCE5C86), // rose
        Color(light: 0x6E9B2F, dark: 0x6E9B2F), // olive
        Color(light: 0x5F7F9C, dark: 0x5F7F9C), // steel
        Color(light: 0x9A6544, dark: 0x9A6544), // walnut
        Color(light: 0x8A8A99, dark: 0x8A8A99), // grey
    ]

    static func color(_ index: Int) -> Color { all[((index % all.count) + all.count) % all.count] }
}

extension RecordType {
    var tint: Color {
        switch self {
        case .expense: Palette.expense
        case .income: Palette.income
        case .transfer: Palette.balance
        }
    }

    var icon: String {
        switch self {
        case .expense: "arrow.up.right"
        case .income: "arrow.down.left"
        case .transfer: "arrow.left.arrow.right"
        }
    }
}

/// The icon of a button that gives way to a spinner while the button does its work.
struct WaitingIcon: View {
    let name: String
    let waiting: Bool

    init(_ name: String, waiting: Bool) {
        self.name = name
        self.waiting = waiting
    }

    var body: some View {
        if waiting { ProgressView().controlSize(.small) } else { Image(systemName: name) }
    }
}

/// An SF Symbol on a tinted circle: categories, accounts, goals.
struct IconBadge: View {
    let icon: String
    let tint: Color
    var size: CGFloat = 36
    var filled = false

    var body: some View {
        Image(systemName: icon)
            .font(.app(size: size * 0.44, weight: .semibold))
            .foregroundStyle(filled ? .white : tint)
            .frame(width: size, height: size)
            .background(filled ? tint : tint.opacity(0.16), in: Circle())
            .accessibilityHidden(true)
    }
}

/// An amount with its currency, coloured by direction: red with a minus for spending, green with a plus for income.
struct MoneyText: View {
    let amount: Minor
    let currency: String
    var type: RecordType?
    var font: Font = .app(.body).weight(.semibold)

    var body: some View {
        Text(text)
            .font(font.monospacedDigit())
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var text: String {
        switch type {
        case .expense: "−" + Money.format(amount, currency)
        case .income: "+" + Money.format(amount, currency)
        default: Money.format(amount, currency)
        }
    }

    private var tint: Color {
        switch type {
        case .expense: Palette.expense
        case .income: Palette.income
        case .transfer: Palette.balance
        case nil: amount < 0 ? Palette.expense : .primary
        }
    }
}

/// One record in a list: category icon, title, account and note, amount.
struct RecordRow: View {
    let record: Record
    let book: Book
    /// Inside an account the transfer direction is shown from that account's side.
    var accountID: UUID?
    /// Inside an account: what was left on it after this record.
    var balanceAfter: Minor?

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: icon, tint: tint, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.rowTitle).lineLimit(1)
                Text(subtitle).font(.rowDetail).foregroundStyle(Palette.note).lineLimit(1)
                if !labels.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(labels) { label in
                            Text(label.name)
                                .font(.app(.caption2).weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .foregroundStyle(AppColors.color(label.color))
                                .background(AppColors.color(label.color).opacity(0.14), in: Capsule())
                        }
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                MoneyText(amount: shownAmount, currency: shownCurrency, type: shownType, font: .adaptive(.app(.body).weight(.semibold), mac: .app(size: 17, weight: .semibold)))
                if record.date >= Date.now.endOfDay {
                    // Not in the balance until its day comes.
                    Text("запланировано").font(.rowCaption).foregroundStyle(Palette.note)
                } else if let balanceAfter {
                    Text("остаток \(Money.format(balanceAfter, shownCurrency))")
                        .font(.rowCaption).monospacedDigit()
                        .foregroundStyle(balanceAfter < 0 ? Palette.expense : Palette.note)
                } else if let original = record.originalAmount, let code = record.originalCurrency {
                    Text(Money.format(original, code)).font(.rowCaption).foregroundStyle(Palette.note)
                } else {
                    Text(record.date.formatted(.dateTime.hour().minute())).font(.rowCaption).foregroundStyle(Palette.note)
                }
                if !record.photoNames.isEmpty {
                    Image(systemName: "paperclip").font(.app(.caption2)).foregroundStyle(.tertiary)
                        .accessibilityLabel("Есть фото")
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var category: Category? { book.category(record.categoryID) }
    private var labels: [RecordLabel] { record.labelIDs.compactMap(book.label) }

    private var icon: String {
        if record.type == .transfer { return "arrow.left.arrow.right" }
        return category?.icon ?? "questionmark"
    }

    private var tint: Color {
        if record.type == .transfer { return Palette.balance }
        return category.map { AppColors.color($0.color) } ?? .gray
    }

    private var title: String {
        if record.type == .transfer {
            let from = book.account(record.accountID)?.name ?? "?"
            let to = book.account(record.toAccountID)?.name ?? "?"
            return "\(from) → \(to)"
        }
        return category?.name ?? tr("Без категории")
    }

    private var subtitle: String {
        var parts: [String] = []
        if record.type != .transfer, let account = book.account(record.accountID) { parts.append(account.name) }
        if !record.payee.isEmpty { parts.append(record.payee) }
        if !record.note.isEmpty, record.note != record.payee { parts.append(record.note) }
        return parts.isEmpty ? record.type.title : parts.joined(separator: " · ")
    }

    /// Inside one account, a transfer shows as money in or out of it.
    private var shownType: RecordType {
        guard record.type == .transfer, let accountID else { return record.type }
        return record.accountID == accountID ? .expense : .income
    }

    private var shownAmount: Minor {
        if record.type == .transfer, let accountID, record.toAccountID == accountID { return record.toAmount ?? record.amount }
        return record.amount
    }

    private var shownCurrency: String {
        if record.type == .transfer, let accountID, record.toAccountID == accountID { return book.currency(of: record.toAccountID) }
        return book.currency(of: record.accountID)
    }
}

/// The period switcher: arrows on the sides, the period in the middle, a menu for week, month, year or everything.
struct PeriodBar: View {
    @Binding var period: Period
    /// The date of the last record on the screen: the arrow goes past today as far as it.
    var latest: Date?
    @State private var choosingDates = false

    var body: some View {
        HStack(spacing: 8) {
            CircleIconButton(icon: "chevron.left", label: tr("Предыдущий период")) { period = period.shifted(by: -1) }
                .disabled(period.mode == .all)
                .opacity(period.mode == .all ? 0.3 : 1)
            Spacer(minLength: 0)
            Menu {
                Picker("Период", selection: Binding(get: { period.mode }, set: { period = Period(mode: $0, anchor: .now) })) {
                    ForEach(PeriodMode.presets) { Text($0.title).tag($0) }
                }
                Button("Свой период…") { choosingDates = true }
                if !period.isCurrent() && period.mode != .all && period.mode != .custom {
                    Button("Вернуться к текущему") { period = Period(mode: period.mode, anchor: .now) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(period.title).font(.app(.headline))
                    Image(systemName: "chevron.down").font(.app(.caption).weight(.bold)).foregroundStyle(Palette.note)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.cardBackground, in: Capsule())
                .overlay { Capsule().strokeBorder(Color.cardStroke) }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .fixedSize()
            Spacer(minLength: 0)
            let atNow = !period.hasNext(latest: latest)
            CircleIconButton(icon: "chevron.right", label: tr("Следующий период")) { period = period.shifted(by: 1) }
                .disabled(atNow)
                .opacity(atNow ? 0.3 : 1)
        }
        .sheet(isPresented: $choosingDates) {
            CustomPeriodForm(period: $period)
                .appAppearance()
        }
    }
}

/// A search field inside a list, above what it searches.
struct ListSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.note).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.note) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Очистить поиск"))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 42)
        .background(Color.primary.opacity(0.07), in: Capsule())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
    }
}

/// The top of a month calendar: the month's name, the way back to today and the arrows, all in the calendar's own card.
struct MonthHeader: View {
    @Binding var month: Period
    /// Whether there is anything to see in the next month.
    var hasNext = true

    var body: some View {
        HStack(spacing: 8) {
            Text(month.title).headingFont().lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if !month.isCurrent() {
                Button("Сегодня") { month = Period(mode: .month) }
                    .font(.app(.footnote).weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent)
            }
            CircleIconButton(icon: "chevron.left", label: tr("Предыдущий период")) { month = month.shifted(by: -1) }
            CircleIconButton(icon: "chevron.right", label: tr("Следующий период")) { month = month.shifted(by: 1) }
                .disabled(!hasNext)
                .opacity(hasNext ? 1 : 0.3)
        }
    }
}

/// Two dates for a period of one's own.
private struct CustomPeriodForm: View {
    @Binding var period: Period
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date.now
    @State private var end = Date.now

    var body: some View {
        NavigationStack {
            FittedSheet {
                VStack(spacing: 10) {
                    DatePicker("С", selection: $start, displayedComponents: .date)
                    Divider()
                    DatePicker("По", selection: $end, in: start..., displayedComponents: .date)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .navigationTitle(tr("Свой период"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Показать") { period = .custom(from: start, to: end); dismiss() }
                }
            }
            .onAppear {
                let range = period.range
                if range != .everything {
                    start = range.start
                    end = AppCalendar.current.date(byAdding: .day, value: -1, to: range.end) ?? range.end
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 260)
        #endif
    }
}

/// A thin bar that fills up: the theme colour, sand from the warning share, red over the limit.
struct ProgressBar: View {
    let value: Double
    var warnAt = 0.8
    var tint: Color?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                // Nothing spent shows an empty track, not a dot.
                if value > 0 {
                    Capsule().fill(color).frame(width: max(8, geo.size.width * min(1, value)))
                }
            }
        }
        .frame(height: 10)
        .accessibilityValue("\(Int((value * 100).rounded())) процентов")
    }

    private var color: Color {
        if let tint, value <= warnAt { return tint }
        if value > 1 { return Palette.expense }
        if value >= warnAt { return Palette.loan }
        return Palette.accent
    }
}

/// A form row that opens a picker: icon, title, value. The navigation link around it adds the chevron.
struct PickerRow: View {
    let title: String
    let value: String
    let icon: String
    var tint: Color = Palette.accent

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: icon, tint: tint, size: 30)
            Text(title)
            Spacer()
            Text(value).foregroundStyle(Palette.note).lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}

/// The headline amount of a screen: a caption over a large number.
struct HeroAmount: View {
    let caption: String
    let amount: Minor
    let currency: String
    /// Puts the hide-amounts eye right after the number.
    var privacyToggle = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(caption).font(.adaptive(.app(.subheadline).weight(.semibold), mac: .app(size: 15, weight: .semibold))).foregroundStyle(Palette.note)
            HStack(spacing: 10) {
                Text(Money.format(amount, currency))
                    .font(.app(size: 34, weight: .bold).monospacedDigit())
                    .foregroundStyle(amount < 0 ? Palette.expense : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityElement(children: .combine)
                if privacyToggle { PrivacyEye() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: privacyToggle ? .contain : .combine)
    }
}

/// A small eye that hides or shows every amount in the app.
struct PrivacyEye: View {
    var body: some View {
        @Bindable var privacy = Privacy.shared
        Button { privacy.hidden.toggle() } label: {
            Image(systemName: privacy.hidden ? "eye.slash" : "eye")
                .font(.app(size: 14, weight: .semibold))
                .foregroundStyle(Palette.note)
                .frame(width: 28, height: 28)
                .background(Color.cardBackground, in: Circle())
                .overlay { Circle().strokeBorder(Color.cardStroke) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(privacy.hidden ? "Показать суммы" : "Скрыть суммы")
        #if os(macOS)
        .help(privacy.hidden ? tr("Показать суммы") : tr("Скрыть суммы"))
        #endif
    }
}

/// A round colour swatch picker.
struct ColorChoice: View {
    @Binding var selection: Int

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
            ForEach(AppColors.all.indices, id: \.self) { index in
                Button { selection = index } label: {
                    Circle()
                        .fill(AppColors.color(index))
                        .frame(width: 34, height: 34)
                        .overlay {
                            if selection == index {
                                Image(systemName: "checkmark").font(.app(.caption).weight(.bold)).foregroundStyle(.white)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Цвет \(index + 1)")
                .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// A grid of icons to choose from.
struct IconChoice: View {
    @Binding var selection: String
    let tint: Color
    /// The subject on show; nil is the one the chosen icon belongs to.
    @State private var opened: String?

    private var group: CategoryIcons.Group {
        CategoryIcons.groups.first { $0.id == opened }
            ?? CategoryIcons.groups.first { $0.icons.contains { $0.symbol == selection } }
            ?? CategoryIcons.groups[0]
    }

    var body: some View {
        let group = group
        VStack(alignment: .leading, spacing: 12) {
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(CategoryIcons.groups) { item in
                            let on = item.id == group.id
                            Button { opened = item.id } label: {
                                Text(item.name)
                                    .font(.app(.footnote).weight(.semibold))
                                    .foregroundStyle(on ? .white : Palette.note)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 34)
                                    .background(on ? Palette.accentStrong : Color.primary.opacity(0.06), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .onAppear { reader.scrollTo(group.id, anchor: .center) }
                .onChange(of: group.id) { _, id in withAnimation { reader.scrollTo(id, anchor: .center) } }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 8)], spacing: 8) {
                ForEach(group.icons, id: \.symbol) { icon in
                    IconButton(symbol: icon.symbol, tint: tint, selection: $selection)
                }
            }
        }
        .padding(.vertical, 4)
        // An icon put from outside (by the name) brings its own subject into view.
        .onChange(of: selection) { _, new in
            if !group.icons.contains(where: { $0.symbol == new }) { opened = nil }
        }
    }
}

/// The icons that fit the name being typed. Nothing when there are none.
struct IconSuggestions: View {
    let name: String
    let tint: Color
    @Binding var selection: String

    var body: some View {
        let symbols = CategoryIcons.suggestions(for: name)
        if !symbols.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Подходят по названию").font(.app(.footnote)).foregroundStyle(Palette.note)
                HStack(spacing: 8) {
                    ForEach(symbols, id: \.self) { IconButton(symbol: $0, tint: tint, selection: $selection) }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

private struct IconButton: View {
    let symbol: String
    let tint: Color
    @Binding var selection: String

    var body: some View {
        Button { selection = symbol } label: {
            IconBadge(icon: symbol, tint: tint, size: 40, filled: selection == symbol)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(CategoryIcons.title(of: symbol))
        .accessibilityAddTraits(selection == symbol ? .isSelected : [])
    }
}

/// The text of an empty list: an icon, a line and an optional button.
struct EmptyHint: View {
    let title: String
    let message: String
    let icon: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.app(size: 34, weight: .semibold)).foregroundStyle(Palette.accent)
            Text(title).font(.app(.headline))
            Text(message).font(.app(.subheadline)).foregroundStyle(Palette.note).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.accentStrong)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

extension Palette {
    /// For filled buttons with white text: the theme colour darkened enough to read on.
    static var accentStrong: Color { AppTheme.shared.shownColor.strong }
}

/// The big coloured amount cell of the forms. On the iPhone it is typed on the app's keypad
/// (`amountKeypad`), so a tap only brings the keypad back; on the Mac it is a text field.
struct AmountInput: View {
    let title: String
    @Binding var text: String
    let tint: Color
    var currency: String
    /// iPhone: whether the keypad is showing and typing into this cell.
    var keypadShown: Binding<Bool>?
    /// The form opens ready to type the amount: the text cursor here on the Mac, the keypad up on the iPhone
    /// (when the amount is still empty, so editing an existing item keeps the form in view).
    var autofocus = true
    /// Set to true to move typing here (from the name field above it); it switches itself off.
    var takeFocus: Binding<Bool>?
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            #if os(iOS)
            Button {
                // The system keyboard and the keypad never show together.
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                keypadShown?.wrappedValue = true
            } label: {
                HStack {
                    Text(text.isEmpty ? "0" : text)
                        .foregroundStyle(text.isEmpty ? tint.opacity(0.45) : tint)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .font(.app(size: 34, weight: .bold).monospacedDigit())
            // VoiceOver reads "Сумма, 450", not a bare number that sounds like a keypad key.
            .accessibilityLabel(title)
            .accessibilityValue(text.isEmpty ? tr("ноль") : text)
            .accessibilityHint("Вводится на цифровой панели")
            #else
            // No title: a grouped Mac form would show it as a label beside the field.
            TextField("", text: $text, prompt: Text("0"))
                .amountOnly($text)
                .focused($focused)
                .task {
                    guard autofocus else { return }
                    // After the panel has risen, or the focus does not stick.
                    try? await Task.sleep(for: .milliseconds(350))
                    focused = true
                }
                .labelsHidden()
                .multilineTextAlignment(.leading)
                .accessibilityLabel(title)
                .font(.app(size: 30, weight: .bold).monospacedDigit())
                .foregroundStyle(tint)
                .textFieldStyle(.plain)
            #endif
            Text(CurrencyCatalog.symbol(currency))
                .font(.app(.title2).weight(.semibold))
                .foregroundStyle(tint.opacity(0.8))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        #if os(iOS)
        .onAppear { if autofocus, text.isEmpty { keypadShown?.wrappedValue = true } }
        #endif
        .inputZone()
        .onChange(of: takeFocus?.wrappedValue ?? false) { _, go in
            guard go else { return }
            #if os(macOS)
            focused = true
            #else
            keypadShown?.wrappedValue = true
            #endif
            takeFocus?.wrappedValue = false
        }
        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(tint.opacity(keypadShown?.wrappedValue == true ? 0.9 : 0.45), lineWidth: keypadShown?.wrappedValue == true ? 2 : 1.5)
        }
    }
}

extension View {
    /// The name field of a form: typed into first, and Return (or Next) moves on to the amount.
    func firstField(_ focused: FocusState<Bool>.Binding, goToAmount: Binding<Bool>, startsFocused: @autoclosure @escaping () -> Bool = true) -> some View {
        self.focused(focused)
            .submitLabel(.next)
            .onSubmit { focused.wrappedValue = false; goToAmount.wrappedValue = true }
            .task {
                // After the panel has risen, or the focus does not stick.
                try? await Task.sleep(for: .milliseconds(450))
                if startsFocused() { focused.wrappedValue = true }
            }
    }

    /// Fills a form once. `onAppear` runs again when a pushed picker goes back, and would undo what was typed.
    func onFirstAppear(_ action: @escaping () -> Void) -> some View { modifier(FirstAppear(action: action)) }

    /// Keeps a text field to an amount: digits and one comma, nothing else.
    func amountOnly(_ text: Binding<String>, decimals: Int = 2) -> some View {
        onChange(of: text.wrappedValue) { _, value in
            let clean = Money.sanitize(value, decimals: decimals)
            if clean != value { text.wrappedValue = clean }
        }
    }

    /// iPhone: the app's number pad under the form while `shown` is on. The Mac types into the field.
    func amountKeypad(text: Binding<String>, shown: Binding<Bool>, doneTitle: String = tr("Готово")) -> some View {
        #if os(iOS)
        safeAreaInset(edge: .bottom, spacing: 0) {
            if shown.wrappedValue {
                AmountKeypad(text: text, nextTitle: doneTitle) { shown.wrappedValue = false }
                    .inputZone()
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.2), value: shown.wrappedValue)
        .dismissInputOnTapOutside(keypadShown: shown)
        // Any text field that brings up the system keyboard sends the keypad away.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            shown.wrappedValue = false
        }
        #else
        self
        #endif
    }
}

extension Font {
    /// One font on the iPhone, a larger one on the Mac, where Finans also sets its text bigger.
    static func adaptive(_ phone: Font, mac: Font) -> Font {
        #if os(macOS)
        mac
        #else
        phone
        #endif
    }

    /// Row titles: body on the iPhone, 17 on the Mac.
    static let rowTitle = adaptive(.app(.body), mac: .app(size: 17, weight: .medium))
    /// Second lines of rows.
    static let rowDetail = adaptive(.app(.footnote), mac: .app(size: 14))
    /// Small captions in rows and tiles.
    static let rowCaption = adaptive(.app(.caption), mac: .app(size: 12))
}

private struct FirstAppear: ViewModifier {
    let action: () -> Void
    @State private var done = false

    func body(content: Content) -> some View {
        content.onAppear {
            guard !done else { return }
            done = true
            action()
        }
    }
}

/// The container of every add and edit form. On the iPhone a navigation stack for the bar and pushed pickers;
/// on the Mac the form sits in the window panel (`entryPanel`) as it is, with the header from `formChrome`,
/// because a navigation stack there would move its buttons into the window's toolbar.
struct FormChrome<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var gateID = UUID()

    var body: some View {
        form
            .onAppear { FormGate.shared.opened(gateID) }
            .onDisappear { FormGate.shared.closed(gateID) }
    }

    @ViewBuilder private var form: some View {
        #if os(macOS)
        content
        #else
        NavigationStack { content }
            .dismissInputOnTapOutside()
        #endif
    }
}

extension View {
    /// Title, cancel and confirm of a form: the navigation bar on the iPhone, the panel's own header on the Mac, like Finans.
    func formChrome<Cancel: View, Confirm: View>(
        _ title: String,
        @ViewBuilder cancel: () -> Cancel,
        @ViewBuilder confirm: () -> Confirm
    ) -> some View {
        #if os(macOS)
        safeAreaInset(edge: .top, spacing: 0) {
            ZStack {
                Text(title).font(.app(.headline)).lineLimit(1).padding(.horizontal, 130)
                HStack {
                    cancel()
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    confirm()
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accentStrong)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Color.screenBottom)
        }
        #else
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { cancel() }
                ToolbarItem(placement: .confirmationAction) { confirm() }
            }
        #endif
    }
}

/// A form row that opens a picker: pushed on the iPhone, in a popover beside the row on the Mac (the panel has no navigation).
struct PickerLink<Destination: View, Label: View>: View {
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> Label
    @State private var showing = false

    var body: some View {
        #if os(macOS)
        Button { showing = true } label: {
            HStack {
                label()
                Image(systemName: "chevron.right").font(.app(.caption).weight(.bold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showing, arrowEdge: .trailing) {
            destination()
                .frame(width: 460, height: 480)
                .appAppearance()
        }
        #else
        NavigationLink(destination: destination, label: label)
        #endif
    }
}

/// A choice of one of a few, in the app's own look: the chosen one is filled with the theme colour and slides over.
struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    /// Choices that need the subscription get a lock.
    var locked: (Value) -> Bool = { _ in false }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ label: String, selection: Binding<Value>, options: [(Value, String)], locked: @escaping (Value) -> Bool = { _ in false }) {
        self.label = label
        _selection = selection
        self.options = options.map { (value: $0.0, title: $0.1) }
        self.locked = locked
    }

    var body: some View {
        let index = options.firstIndex { $0.value == selection }
        // One pill for all: it slides under the titles, and the white titles show only where it is.
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                Button { selection = option.value } label: { title(option, Palette.note) }
                    .buttonStyle(SteadyButtonStyle())
                    .accessibilityAddTraits(option.value == selection ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .background { pill(at: index) }
        .overlay {
            HStack(spacing: 0) { ForEach(options, id: \.value) { title($0, .white) } }
                .mask { pill(at: index) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(4)
        .background(Color.primary.opacity(0.06), in: Capsule())
        .overlay { Capsule().strokeBorder(Color.primary.opacity(0.08)) }
        .animation(reduceMotion ? nil : SegmentedMotion.slide, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func title(_ option: (value: Value, title: String), _ color: Color) -> some View {
        HStack(spacing: 4) {
            Text(option.title)
            if locked(option.value) { Image(systemName: "lock.fill").font(.app(.caption2)) }
        }
        .font(.app(size: 14, weight: .bold))
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 38)
        .contentShape(Capsule())
    }

    private func pill(at index: Int?) -> some View {
        let colors = AppTheme.shared.shownColor.segment
        return GeometryReader { area in
            if let index {
                let width = area.size.width / CGFloat(max(1, options.count))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .overlay { Capsule().strokeBorder(.white.opacity(0.18)) }
                    .shadow(color: colors[0].opacity(0.45), radius: 6, y: 2)
                    .frame(width: width)
                    .offset(x: width * CGFloat(index))
            }
        }
    }
}

/// Fades in when it appears. A transition would keep the page before under it: its numbers show through,
/// and its height holds the scroll view.
private struct FadeIn: ViewModifier {
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.easeOut(duration: 0.22)) { shown = true } }
    }
}

extension View {
    func fadesIn() -> some View { modifier(FadeIn()) }
}

private enum SegmentedMotion {
    static let duration = 0.28
    /// Ends exactly in time. A spring creeps on after it, and a page built then froze the pill a few points short.
    static let slide = Animation.timingCurve(0.35, 0, 0.15, 1, duration: duration)
    /// Slid and stopped, with a couple of frames to spare.
    static let settled = duration + 0.06
}

/// No dimming under the finger: the title blinked before the pill set off.
private struct SteadyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// The same choice for heavy pages: the pill slides first, the page changes when it has arrived.
/// Building charts in the middle of the slide made it stop and jump.
struct SettledChoice<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let options: [(Value, String)]
    @State private var chosen: Value

    init(_ label: String, selection: Binding<Value>, options: [(Value, String)]) {
        self.label = label
        _selection = selection
        self.options = options
        _chosen = State(initialValue: selection.wrappedValue)
    }

    var body: some View {
        SegmentedChoice(label, selection: $chosen, options: options)
            .task(id: chosen) {
                guard chosen != selection else { return }
                try? await Task.sleep(for: .seconds(SegmentedMotion.settled))
                if !Task.isCancelled { selection = chosen }
            }
            .onChange(of: selection) { _, new in chosen = new }
    }
}
