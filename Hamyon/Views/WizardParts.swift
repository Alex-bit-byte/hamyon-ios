import SwiftUI

// The building blocks of the step-by-step entry in «Планы», as on Android: a new budget, planned payment, goal,
// debt or loan is made in steps; fixing an existing one stays a single form.

/// The frame of a step screen: the progress bar, the page of the step and a big button at the bottom.
/// `problem` names what stops the user from leaving the step; on the last step the button saves.
struct WizardScreen<Content: View>: View {
    let firstTitle: String
    let title: String
    let count: Int
    var saveTitle = tr("Сохранить")
    /// Something was typed or chosen: leaving asks first.
    let dirty: Bool
    let problemTitle: String
    let problem: (Int) -> String?
    /// True when saving waits for an answer: the screen that asked then saves and closes by itself.
    var asksFirst: () -> Bool = { false }
    let onSave: () -> Void
    @ViewBuilder let content: (Int) -> Content

    private let close = SheetCloser()
    @State private var index = 0
    @State private var forward = true
    @State private var message: String?
    @State private var leaving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FormChrome {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule().fill(i <= index ? Palette.accent : Color.cardStroke).frame(height: 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .accessibilityHidden(true)

                ZStack {
                    content(index)
                        .id(index)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: forward ? .trailing : .leading),
                            removal: .move(edge: forward ? .leading : .trailing)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                Button(action: next) { PrimaryLabel(title: index == count - 1 ? saveTitle : tr("Далее")) }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .background { AppBackground() }
            .formChrome(index == 0 ? firstTitle : title) {
                Button(action: back) {
                    if index > 0 { Image(systemName: "chevron.left") } else { Text("Отмена") }
                }
                .accessibilityLabel(index > 0 ? "Назад" : "Отмена")
            } confirm: {
                EmptyView()
            }
            .alert(problemTitle, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: { Text(message ?? "") }
            .leaveGuard(dirty: dirty, asking: $leaving) { close() }
        }
    }

    private func move(to new: Int) {
        forward = new > index
        withAnimation(.easeOut(duration: 0.25)) { index = new }
    }

    private func back() {
        if index > 0 { move(to: index - 1) } else if dirty { leaving = true } else { close() }
    }

    private func next() {
        if let found = problem(index) { message = found; return }
        if index < count - 1 { move(to: index + 1); return }
        if asksFirst() { return }
        onSave()
        close()
    }
}

/// The question of a step.
struct WizardQuestion: View {
    let text: String
    var hint: String?

    init(_ text: String, hint: String? = nil) {
        self.text = text
        self.hint = hint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text).font(.app(size: 20, weight: .bold))
            if let hint { Text(hint).font(.app(size: 13, weight: .semibold)).foregroundStyle(Palette.note) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

/// What is chosen already: the amount or the name, the icons of the choice and a note.
struct WizardSummary: View {
    let text: String
    var icons: [(String, Int)] = []
    var note = ""

    var body: some View {
        HStack(spacing: 8) {
            Text(text).font(.app(size: 18, weight: .bold)).lineLimit(1)
            Spacer(minLength: 4)
            HStack(spacing: -6) {
                ForEach(Array(icons.prefix(4).enumerated()), id: \.offset) { _, icon in
                    IconBadge(icon: icon.0, tint: AppColors.color(icon.1), size: 26)
                }
            }
            if !note.isEmpty { Text(note).foregroundStyle(Palette.note).lineLimit(1) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// A scrolling page: everything below the summary.
struct WizardPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .dismissInputOnTapOutside()
    }
}

/// A page with something fixed on top (the summary) and the scrolling part under it.
struct WizardPageWithSummary<Summary: View, Content: View>: View {
    @ViewBuilder let summary: Summary
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 10) {
            summary.padding(.horizontal, 16)
            WizardPage { content }
        }
    }
}

/// The big amount in the middle of a step and the keypad under it.
struct WizardAmount<Below: View>: View {
    @Binding var text: String
    let currency: String
    var tint: Color = .primary
    @ViewBuilder let below: Below
    #if os(macOS)
    @FocusState private var typing: Bool
    #endif

    init(text: Binding<String>, currency: String, tint: Color = .primary, @ViewBuilder below: () -> Below = { EmptyView() }) {
        _text = text
        self.currency = currency
        self.tint = tint
        self.below = below()
    }

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 14) {
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(text.isEmpty ? "0" : text)
                        .font(.app(size: text.count > 9 ? 40 : 58, weight: .bold).monospacedDigit())
                        .foregroundStyle(text.isEmpty ? Palette.mute : tint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(CurrencyCatalog.symbol(currency)).font(.app(size: 22)).foregroundStyle(Palette.mute)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Сумма")
                .accessibilityValue("\(text.isEmpty ? "0" : text) \(CurrencyCatalog.symbol(currency))" as String)
                below
                Spacer(minLength: 0)
            }
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [",", "0", "⌫"]], id: \.self) { row in
                    GridRow { ForEach(row, id: \.self) { key($0) } }
                }
            }
        }
        .padding(.horizontal, 16)
        .sensoryFeedback(.selection, trigger: text)
        #if os(macOS)
        // The keyboard types as well as the keys on the screen.
        .focusable()
        .focusEffectDisabled()
        .focused($typing)
        .task {
            // After the panel has risen, or the focus does not stick.
            try? await Task.sleep(for: .milliseconds(350))
            typing = true
        }
        .onKeyPress(phases: [.down, .repeat]) { press in
            guard press.modifiers.subtracting([.numericPad, .capsLock]).isEmpty else { return .ignored }
            // The backspace key arrives as U+007F, while `.delete` is U+0008.
            if press.key == .delete || press.characters == "\u{7F}" { type("⌫"); return .handled }
            guard let symbol = press.characters.first, symbol.isASCII, symbol.isNumber || symbol == "," || symbol == "." else { return .ignored }
            type(symbol == "." ? "," : String(symbol))
            return .handled
        }
        #endif
    }

    private func type(_ symbol: String) {
        var value = text
        if symbol == "⌫" {
            if !value.isEmpty { value.removeLast() }
        } else if value == "0", symbol != "," {
            value = symbol
        } else {
            value += symbol
        }
        text = Money.sanitize(value)
    }

    private func key(_ symbol: String) -> some View {
        Button { type(symbol) } label: {
            Group {
                if symbol == "⌫" { Image(systemName: "delete.left") } else { Text(symbol) }
            }
            .font(.app(size: 24, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol == "⌫" ? tr("Стереть") : symbol)
    }
}

/// A wrapping row of options: a term, a rate, how often.
struct WizardChips: View {
    let titles: [String]
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        WrapLayout(spacing: 6) {
            ForEach(titles.indices, id: \.self) { i in
                let on = i == selected
                Button { onSelect(i) } label: {
                    Text(titles[i])
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(on ? Palette.accent : .primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(on ? Palette.accent.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Palette.accent : Color.cardStroke) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Lays children in rows, moving to the next row when one does not fit.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { y += row + spacing; x = 0; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: widest, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { y += row + spacing; x = bounds.minX; row = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// A big tile with an icon: a category, a goal or a loan preset.
struct WizardTile: View {
    let icon: String
    let tint: Color
    let name: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                IconBadge(icon: icon, tint: tint, size: 44)
                Text(name).font(.app(size: 12, weight: .semibold)).multilineTextAlignment(.center).lineLimit(2)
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
}

/// The dashed tile with a plus: make a new category without leaving the step.
private struct NewCategoryTile: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.cardStroke)
                Image(systemName: "plus")
                    .font(.app(size: 20, weight: .bold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 46, height: 46)
                    .background(Palette.accent.opacity(0.16), in: Circle())
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The small triangle that ties a row of subcategories to the tile above it.
private struct TilePointer: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// Categories three in a row with a plus at the end; under the row of a chosen one go its subcategories, also with a plus.
/// A chosen one without subcategories gets only a small «+ Подкатегория» under its tile.
/// `lockSubcategories` marks the ones that need the subscription (records and payments, not budgets).
struct CategoryTiles: View {
    let kind: CategoryKind
    let selected: [UUID]
    let onPick: (UUID) -> Void
    let onCreated: (UUID) -> Void
    var lockSubcategories = true

    @Environment(Store.self) private var store
    @State private var editing: CategoryEditorRequest?
    @State private var paywall: PlusFeature?

    var body: some View {
        let book = store.book
        let chosenParents = Set(selected.compactMap { book.category($0) }.map { $0.parentID ?? $0.id })
        let top = book.topCategories(kind).filter { !$0.hidden }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array((top.map { Optional($0) } + [nil]).chunked(3).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, category in
                        if let category {
                            WizardTile(icon: category.icon, tint: AppColors.color(category.color), name: category.name,
                                       on: chosenParents.contains(category.id)) { onPick(category.id) }
                        } else {
                            NewCategoryTile(label: tr("Новая категория")) {
                                editing = CategoryEditorRequest(category: nil, parent: nil, kind: kind)
                            }
                        }
                    }
                    ForEach(0..<(3 - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                }
                let chosen = row.compactMap { $0 }.filter { chosenParents.contains($0.id) }
                let withChildren = chosen.filter { !children(of: $0, book: book).isEmpty }
                if withChildren.count < chosen.count {
                    // Nothing to choose from yet: only a small button right under the tile it belongs to.
                    HStack(spacing: 8) {
                        ForEach(0..<3, id: \.self) { column in
                            if column < row.count, let category = row[column], chosenParents.contains(category.id),
                               !withChildren.contains(category) {
                                firstSubcategoryButton(of: category)
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: 0)
                            }
                        }
                    }
                }
                ForEach(withChildren) { parent in
                    subcategories(of: parent, column: row.firstIndex(of: parent) ?? 0, named: chosen.count > 1, book: book)
                }
            }
        }
        .entryPanel(item: $editing, height: 720) { request in
            CategoryForm(request: request) { id in
                // Subcategories can be made freely but chosen in records only with the subscription.
                if request.parent == nil || !lockSubcategories || Entitlements.shared.isPlus { onCreated(id) }
            }
            .appAppearance()
        }
        .paywall($paywall)
    }

    private func children(of parent: Category, book: Book) -> [Category] {
        book.children(of: parent.id).filter { !$0.hidden }
    }

    private func addSubcategory(to parent: Category) {
        editing = CategoryEditorRequest(category: nil, parent: parent, kind: parent.kind)
    }

    private func firstSubcategoryButton(of parent: Category) -> some View {
        Button { addSubcategory(to: parent) } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus").font(.app(size: 11, weight: .bold))
                Text("Подкатегория").font(.app(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(Palette.accent.opacity(0.16), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Новая подкатегория")
        .accessibilityValue(parent.name)
    }

    /// The subcategories of a chosen tile, no wider than they need, with a pointer to the tile in `column`.
    /// With several tiles chosen in one row (budgets) the pointer could mean any of them: the name says whose they are.
    private func subcategories(of parent: Category, column: Int, named: Bool, book: Book) -> some View {
        let children = children(of: parent, book: book)
        let columns = min(4, children.count + 1)
        let side: Alignment = column == 0 ? .leading : column == 1 ? .center : .trailing
        return VStack(alignment: .leading, spacing: 8) {
            if named {
                Text(parent.name).font(.app(size: 12, weight: .semibold)).foregroundStyle(Palette.note).padding(.horizontal, 8)
            }
            subcategoryGrid(children, of: parent, columns: columns)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .frame(maxWidth: columns < 4 ? CGFloat(columns) * 92 : .infinity)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .frame(maxWidth: .infinity, alignment: side)
        .overlay(alignment: .top) {
            if !named {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { index in
                        TilePointer()
                            .fill(index == column ? Color.cardBackground : .clear)
                            .frame(width: 18, height: 8)
                            .frame(maxWidth: .infinity)
                    }
                }
                .offset(y: -7)
                .accessibilityHidden(true)
            }
        }
    }

    private func subcategoryGrid(_ children: [Category], of parent: Category, columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: columns), spacing: 8) {
            ForEach(children) { child in
                let on = selected.contains(child.id)
                let locked = lockSubcategories && !Entitlements.shared.isPlus && !on
                let tint = AppColors.color(child.color)
                Button {
                    if locked { paywall = .subcategories } else { onPick(child.id) }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: child.icon)
                            .font(.app(size: 20, weight: .semibold))
                            .foregroundStyle(on ? .white : tint)
                            .frame(width: 46, height: 46)
                            .background(on ? tint : tint.opacity(0.18), in: Circle())
                            .overlay { if on { Circle().strokeBorder(Palette.accent, lineWidth: 2) } }
                            .overlay(alignment: .bottomTrailing) {
                                if locked { Image(systemName: "lock.fill").font(.app(size: 11)).foregroundStyle(Palette.note) }
                            }
                        Text(child.name)
                            .font(.app(size: 11, weight: .semibold))
                            .foregroundStyle(on ? Palette.accent : .primary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Button { addSubcategory(to: parent) } label: {
                VStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.app(size: 18, weight: .bold))
                        .frame(width: 46, height: 46)
                        .background(Palette.accent.opacity(0.16), in: Circle())
                    Text("Добавить").font(.app(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Новая подкатегория")
            .accessibilityValue(parent.name)
        }
    }
}

/// Accounts as tiles, two in a row. `blocked` is greyed out (the account a transfer starts from).
struct AccountTiles: View {
    let selection: UUID?
    var blocked: UUID?
    let onPick: (UUID) -> Void

    @Environment(Store.self) private var store

    var body: some View {
        let book = store.book
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
            ForEach(book.sortedAccounts()) { account in
                let on = account.id == selection
                let balance = book.balance(of: account.id)
                Button { onPick(account.id) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 30)
                            Text(account.name).font(.app(size: 13, weight: .semibold)).foregroundStyle(Palette.note).lineLimit(1)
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
}

/// A result card: a title, a big number and a line under it.
struct WizardResult: View {
    let title: String
    let value: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(size: 13, weight: .semibold)).foregroundStyle(Palette.note)
            Text(value).font(.app(size: 24, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(note).font(.app(size: 13)).foregroundStyle(Palette.note)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Palette.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// A small caption over a group of choices.
struct WizardCaption: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.app(size: 13, weight: .bold)).foregroundStyle(Palette.note).padding(.horizontal, 4)
    }
}

/// Any number of rows ticked from a list (accounts or labels of a budget).
struct WizardChecklist: View {
    let title: String
    var footer: String?
    let rows: [(id: UUID, title: String, icon: String, tint: Color)]
    @Binding var selection: [UUID]

    var body: some View {
        List {
            ListSection {
                ForEach(rows, id: \.id) { row in
                    checkRow(row.title, icon: row.icon, tint: row.tint, on: selection.contains(row.id)) { toggle(&selection, row.id) }
                }
            } footer: {
                if let footer { Text(footer) }
            }
            .cardRows()
        }
        .appListStyle()
        .navigationTitle(title)
    }
}

extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
