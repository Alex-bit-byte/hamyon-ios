import SwiftUI

struct ShoppingRef: Hashable { let id: UUID }

/// The colour of a list by its icon.
private func listTint(_ icon: String) -> Color {
    switch icon {
    case "cart.fill": Color(red: 0x2F / 255, green: 0xB5 / 255, blue: 0xB0 / 255)
    case "pills.fill": Color(red: 0xD9 / 255, green: 0x6B / 255, blue: 0x93 / 255)
    case "house.fill": Color(red: 0x4C / 255, green: 0x8D / 255, blue: 0xE8 / 255)
    default: Color(red: 0xE0 / 255, green: 0x8A / 255, blue: 0x45 / 255)
    }
}

/// The icon of a list the user named themselves.
private let ownIcon = "bag.fill"

/// "Осталось 3 из 5", "Всё куплено", "Что нужно купить".
private func line(of list: ShoppingList) -> String {
    let left = list.items.filter { !$0.done }.count
    if list.items.isEmpty { return tr("Что нужно купить") }
    if left == 0 { return tr("Всё куплено") }
    return tr("Осталось \(left) из \(list.items.count)")
}

/// The line of the shopping tile in the Planning tab.
func shoppingTileLine(_ book: Book) -> String {
    let items = (book.shopping ?? []).flatMap(\.items)
    if items.isEmpty { return tr("Что нужно купить") }
    let left = items.filter { !$0.done }.count
    return left == 0 ? tr("Всё куплено") : tr("Осталось \(left) из \(items.count)")
}

// MARK: - All lists

struct ShoppingView: View {
    @Environment(Store.self) private var store
    @State private var creating = false

    var body: some View {
        let book = store.book
        let lists = book.shopping ?? []
        ScrollView {
            VStack(spacing: 12) {
                if lists.isEmpty {
                    EmptyHint(title: tr("Списков пока нет"), message: tr("Заведите первый: продукты, аптека, всё для дома."), icon: "cart")
                        .padding(.top, 30)
                }
                ForEach(lists) { list in
                    NavigationLink(value: ShoppingRef(id: list.id)) { card(list, book) }
                        .buttonStyle(.plain)
                }
            }
            .padding(16)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle(tr("Покупки"))
        .inlineTitle()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { creating = true } label: { PrimaryLabel(title: tr("＋ Новый список")) }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .entryPanel(isPresented: $creating, height: 420) { NewShoppingList().appAppearance() }
    }

    private func card(_ list: ShoppingList, _ book: Book) -> some View {
        let tint = listTint(list.icon)
        let total = list.items.reduce(Minor(0)) { $0 + ($1.price ?? 0) }
        let progress = list.items.isEmpty ? 0 : Double(list.items.filter(\.done).count) / Double(list.items.count)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconBadge(icon: list.icon, tint: tint, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.name).font(.app(.headline))
                    let about = total > 0 && list.items.contains { !$0.done }
                        ? tr("\(line(of: list)) · около \(Money.format(total, book.baseCurrency))") : line(of: list)
                    Text(about).font(.app(.footnote)).foregroundStyle(Palette.note).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.app(.footnote).weight(.bold)).foregroundStyle(.tertiary)
            }
            ProgressView(value: progress).tint(tint)
        }
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A new list: a name typed or one of the names used before.
private struct NewShoppingList: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    private let close = SheetCloser()
    private let settings = AppSettings.shared
    @State private var name = ""
    @FocusState private var focused: Bool

    private var recent: [String] {
        var seen = Set<String>()
        let own = (store.book.shopping ?? []).filter { $0.icon == ownIcon }.map(\.name)
        return (settings.shoppingNames + own).filter { seen.insert($0.lowercased()).inserted }.prefix(10).map { $0 }
    }

    var body: some View {
        FormChrome {
            Form {
                if !recent.isEmpty {
                    ListSection(tr("Вы вводили")) {
                        ForEach(recent, id: \.self) { title in
                            Button(title) { create(title) }.foregroundStyle(.primary)
                        }
                    }
                    .cardRows()
                }
                ListSection {
                    TextField("Своё название", text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { create(name) }
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(tr("Новый список")) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Создать") { create(name) }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .onAppear { focused = true }
        }
    }

    private func create(_ text: String) {
        let clean = String(text.trimmingCharacters(in: .whitespaces).prefix(40))
        guard !clean.isEmpty else { return }
        let list = ShoppingList(name: clean, icon: ownIcon)
        store.update { $0.shopping = ($0.shopping ?? []) + [list] }
        settings.shoppingNames = Array(([clean] + settings.shoppingNames.filter { $0.caseInsensitiveCompare(clean) != .orderedSame }).prefix(10))
        close()
        // The new list opens at once, ready for typing.
        DispatchQueue.main.async { router.planningPath.append(ShoppingRef(id: list.id)) }
    }
}

// MARK: - One list

struct ShoppingListView: View {
    let listID: UUID
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @FocusState private var adding: Bool
    @State private var editing: ShoppingItem?
    @State private var renaming = false
    @State private var deleting = false
    @State private var staples = false

    var body: some View {
        if let list = store.book.shoppingList(listID) {
            content(list, store.book)
        }
    }

    private func change(_ action: @escaping (ShoppingList) -> ShoppingList) {
        store.update { $0 = $0.updatingShopping(listID, action) }
    }

    private func add(_ name: String) {
        // The price from any list: bread costs the same wherever it is written.
        let price = store.book.priceOf(name)
        change { $0.adding(name, price: price) }
    }

    private func content(_ list: ShoppingList, _ book: Book) -> some View {
        let tint = listTint(list.icon)
        let done = list.items.filter(\.done)
        let open = list.items.filter { !$0.done }
        return List {
            ListSection {
                Button { staples = true } label: {
                    HStack {
                        Text("Постоянные покупки").font(.app(.body).weight(.semibold)).foregroundStyle(Palette.accent)
                        Spacer()
                        if !list.staples.isEmpty { Text("\(list.staples.count)").font(.app(.footnote)).foregroundStyle(Palette.note) }
                        Image(systemName: "chevron.right").font(.app(.footnote).weight(.bold)).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
            .cardRows()
            if !open.isEmpty {
                ListSection { rows(open, tint, book) }.cardRows()
            }
            if !done.isEmpty {
                ListSection(tr("В корзине · \(done.count)")) { rows(done, tint, book) }.cardRows()
            }
        }
        .appListStyle()
        .scrollDismissesKeyboard(.interactively)
        .dismissInputOnTapOutside()
        .navigationTitle(list.name)
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { renaming = true } label: { Label("Переименовать", systemImage: "pencil") }
                    if !done.isEmpty {
                        Button { change { var l = $0; for i in l.items.indices { l.items[i].done = false }; return l } } label: {
                            Label("Вернуть всё в список", systemImage: "arrow.uturn.backward")
                        }
                        Button { change { $0.recorded() } } label: { Label("Убрать купленное", systemImage: "checkmark.circle") }
                    }
                    Button(role: .destructive) { deleting = true } label: { Label("Удалить список", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Действия со списком")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(list, book, hasDone: !done.isEmpty) }
        .onAppear {
            if list.items.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { adding = true } }
        }
        .entryPanel(isPresented: $staples, height: 560) { StaplesSheet(listID: listID).appAppearance() }
        .entryPanel(item: $editing, height: 460) { item in
            ShoppingItemSheet(item: item, onSave: { saved in change { $0.changing(saved) } }, onDelete: {
                change { var l = $0; l.items.removeAll { $0.id == item.id }; return l }
            }).appAppearance()
        }
        .sheet(isPresented: $renaming) { RenameShoppingList(current: list.name) { name in change { var l = $0; l.name = name; return l } }.appAppearance() }
        .appDialog(isPresented: $deleting, title: tr("Удалить «\(list.name)»?"),
                   choices: [DialogChoice(title: tr("Удалить"), icon: "trash") {
                       dismiss()
                       store.update { $0.shopping?.removeAll { $0.id == listID } }
                   }])
    }

    private func rows(_ items: [ShoppingItem], _ tint: Color, _ book: Book) -> some View {
        ForEach(items) { item in
            HStack(spacing: 10) {
                Button { editing = item } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.app(.body).weight(.semibold))
                            .strikethrough(item.done)
                            .foregroundStyle(item.done ? Color.secondary : Color.primary)
                        if !item.quantity.isEmpty { Text(item.quantity).font(.app(.footnote)).foregroundStyle(Palette.note) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                PriceField(item: item, currency: CurrencyCatalog.symbol(book.baseCurrency)) { price in
                    change { list in
                        guard let current = list.items.first(where: { $0.id == item.id }) else { return list }
                        var next = current
                        next.price = price
                        return list.changing(next)
                    }
                }
                CheckCircle(done: item.done, tint: tint, label: tr("Купил: \(item.name)")) { change { $0.toggled(item.id) } }
            }
            .swipeActions(edge: .trailing) {
                Button { change { var l = $0; l.items.removeAll { $0.id == item.id }; return l } } label: { Label("Удалить", systemImage: "trash") }
                    .tint(Palette.expense)
            }
        }
    }

    private func bottomBar(_ list: ShoppingList, _ book: Book, hasDone: Bool) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("Добавить товар", text: $typed)
                    .focused($adding)
                    .submitLabel(.done)
                    // "Готово" adds and keeps the keyboard: things are typed one after another.
                    .onSubmit { if !typed.trimmingCharacters(in: .whitespaces).isEmpty { add(typed); typed = ""; adding = true } }
                Button { add(typed); typed = ""; adding = true } label: {
                    Image(systemName: "plus.circle.fill").font(.app(size: 26)).foregroundStyle(Palette.accent)
                }
                .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Добавить товар")
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.cardStroke) }
            if hasDone {
                let total = list.doneTotal
                Button {
                    router.newRecord(type: .expense, amount: total > 0 ? total : nil, shoppingID: list.id)
                } label: {
                    PrimaryLabel(title: total > 0 ? tr("Записать расход") + " · " + Money.format(total, book.baseCurrency) : tr("Записать расход"))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// The empty circle on the right of a row, filled when the thing is in the basket.
struct CheckCircle: View {
    let done: Bool
    let tint: Color
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if done {
                    Circle().fill(tint)
                    Image(systemName: "checkmark").font(.app(size: 13, weight: .bold)).foregroundStyle(.white)
                } else {
                    Circle().strokeBorder(Palette.mute, lineWidth: 2)
                }
            }
            .frame(width: 26, height: 26)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}

/// The price in the row: tap and type. It is saved as it is typed, so nothing is lost.
private struct PriceField: View {
    let item: ShoppingItem
    let currency: String
    let onPrice: (Minor?) -> Void
    @State private var text: String
    @FocusState private var focused: Bool

    init(item: ShoppingItem, currency: String, onPrice: @escaping (Minor?) -> Void) {
        self.item = item
        self.currency = currency
        self.onPrice = onPrice
        _text = State(initialValue: item.price.map { Money.editable($0) } ?? "")
    }

    var body: some View {
        HStack(spacing: 4) {
            TextField("цена", text: $text)
                .focused($focused)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .font(.app(.body))
            if !text.isEmpty { Text(currency).font(.app(.footnote)).foregroundStyle(Palette.note) }
        }
        .padding(.horizontal, 10)
        .frame(width: 100, height: 40)
        .background(Palette.mute.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onChange(of: text) { _, new in
            let clean = Money.sanitize(new)
            if clean != new { text = clean; return }
            onPrice(Money.parse(clean).flatMap { $0 > 0 ? $0 : nil })
        }
        // A price changed elsewhere (the sheet of the thing) shows here unless it is being typed.
        .onChange(of: item.price) { _, new in
            if !focused { text = new.map { Money.editable($0) } ?? "" }
        }
        .accessibilityLabel("Цена: \(item.name)")
    }
}

private struct RenameShoppingList: View {
    let current: String
    let onSave: (String) -> Void
    private let close = SheetCloser()
    @State private var name = ""

    var body: some View {
        FormChrome {
            FittedSheet {
                TextField("Название", text: $name)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 54)
                    .background(Color.cardBackground, in: Capsule())
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
            .formChrome(tr("Переименовать")) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") { onSave(String(name.trimmingCharacters(in: .whitespaces).prefix(40))); close() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .onAppear { name = current }
        }
        #if os(macOS)
        .presentationDetents([.height(260)])
        #endif
    }
}

/// A thing in a list or among the staples: name, quantity, price.
struct ShoppingItemSheet: View {
    let item: ShoppingItem
    let onSave: (ShoppingItem) -> Void
    let onDelete: () -> Void
    private let close = SheetCloser()
    @State private var name = ""
    @State private var quantity = ""
    @State private var price = ""

    var body: some View {
        FormChrome {
            Form {
                ListSection {
                    TextField("Название", text: $name)
                    TextField("Количество", text: $quantity)
                    TextField("Цена за всё", text: $price)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .onChange(of: price) { _, new in let clean = Money.sanitize(new); if clean != new { price = clean } }
                }
                .cardRows()
                ListSection {
                    Button(role: .destructive) { onDelete(); close() } label: {
                        Label("Удалить товар", systemImage: "trash").foregroundStyle(Palette.expense)
                    }
                }
                .cardRows()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome(tr("Товар")) {
                Button("Отмена") { close() }
            } confirm: {
                Button("Сохранить") {
                    var saved = item
                    saved.name = String(name.trimmingCharacters(in: .whitespaces).prefix(60))
                    if saved.name.isEmpty { saved.name = item.name }
                    saved.quantity = String(quantity.trimmingCharacters(in: .whitespaces).prefix(20))
                    saved.price = Money.parse(price).flatMap { $0 > 0 ? $0 : nil }
                    onSave(saved)
                    close()
                }
            }
            .onAppear {
                name = item.name
                quantity = item.quantity
                price = item.price.map { Money.editable($0) } ?? ""
            }
        }
    }
}

// MARK: - Staples

/// The set "always bought": take off what is not needed and add the rest to the list with one tap.
private struct StaplesSheet: View {
    let listID: UUID
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    /// What the user flipped by hand; everything in the set that is not in the list yet starts ticked.
    @State private var flipped: Set<String> = []
    @State private var typed = ""
    @State private var editing: ShoppingItem?

    private var list: ShoppingList { store.book.shoppingList(listID) ?? ShoppingList(name: "") }

    private func change(_ action: @escaping (ShoppingList) -> ShoppingList) {
        store.update { $0 = $0.updatingShopping(listID, action) }
    }

    var body: some View {
        let list = list
        let tint = listTint(list.icon)
        let inList = Set(list.items.filter { !$0.done }.map { $0.name.lowercased() })
        let frequent = list.frequent.map { ShoppingItem(name: $0, price: list.prices[$0.lowercased()]) }
        func picked(_ item: ShoppingItem) -> Bool { (!inList.contains(item.name.lowercased())) != flipped.contains(item.name.lowercased()) }
        func flip(_ item: ShoppingItem) {
            let key = item.name.lowercased()
            if flipped.contains(key) { flipped.remove(key) } else { flipped.insert(key) }
        }
        let chosen = list.staples.filter(picked) + frequent.filter { flipped.contains($0.name.lowercased()) }
        let fresh = list.items.filter { item in !list.staples.contains { $0.name.caseInsensitiveCompare(item.name) == .orderedSame } }.count
        return FormChrome {
            List {
                if list.staples.isEmpty {
                    ListSection { Text("Добавьте сюда то, что берёте всегда: потом весь набор попадает в список одним нажатием.").foregroundStyle(Palette.note) }.cardRows()
                } else {
                    ListSection {
                        ForEach(list.staples) { item in
                            stapleRow(item, picked: picked(item), inList: inList.contains(item.name.lowercased()), tint: tint,
                                      onPick: { flip(item) }, onEdit: { editing = item })
                        }
                    }
                    .cardRows()
                }
                if !frequent.isEmpty {
                    ListSection(tr("Часто берёте")) {
                        ForEach(frequent) { item in
                            stapleRow(item, picked: flipped.contains(item.name.lowercased()), inList: false, tint: tint,
                                      onPick: { flip(item) }, onEdit: { flip(item) })
                        }
                    }
                    .cardRows()
                }
                if fresh > 0 {
                    ListSection {
                        Button("Запомнить товары из списка · \(fresh)") { change { $0.keeping($0.items) } }
                            .foregroundStyle(Palette.accent)
                    }
                    .cardRows()
                }
                ListSection {
                    TextField("Добавить в постоянные", text: $typed)
                        .submitLabel(.done)
                        .onSubmit { keep(typed) }
                }
                .cardRows()
            }
            .appListStyle()
            .formChrome(tr("Постоянные покупки")) {
                Button("Закрыть") { close() }
            } confirm: {
                Button("В список · \(chosen.count)") {
                    // What was picked from the often-bought stays in the set too.
                    change { $0.keeping(chosen).addingStaples(chosen) }
                    close()
                }
                .disabled(chosen.isEmpty)
            }
            .entryPanel(item: $editing, height: 460) { item in
                ShoppingItemSheet(item: item, onSave: { saved in change { $0.changingStaple(saved) } }, onDelete: {
                    change { var l = $0; l.staples.removeAll { $0.id == item.id }; return l }
                }).appAppearance()
            }
        }
    }

    private func keep(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        let price = store.book.priceOf(clean)
        change { $0.keeping([ShoppingItem(name: clean, price: price)]) }
        typed = ""
    }

    private func stapleRow(_ item: ShoppingItem, picked: Bool, inList: Bool, tint: Color, onPick: @escaping () -> Void, onEdit: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Button(action: onEdit) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.app(.body).weight(.semibold))
                        let note = [item.quantity.isEmpty ? nil : item.quantity, inList ? tr("уже в списке") : nil].compactMap { $0 }.joined(separator: " · ")
                        if !note.isEmpty { Text(note).font(.app(.footnote)).foregroundStyle(Palette.note) }
                    }
                    Spacer()
                    if let price = item.price {
                        Text(Money.format(price, store.book.baseCurrency)).font(.app(.body)).foregroundStyle(Palette.note)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            CheckCircle(done: picked, tint: tint, label: tr("Выбрать: \(item.name)"), action: onPick)
        }
    }
}
