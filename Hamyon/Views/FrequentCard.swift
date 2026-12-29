import SwiftUI

/// What was just recorded from a tile, for the line with «Отменить» at the bottom of Home.
@Observable
final class FrequentEntry {
    static let shared = FrequentEntry()

    struct Done: Equatable {
        let recordID: UUID
        let tileID: String
        let text: String
        let at: Date
    }

    private(set) var done: Done?

    func add(_ expense: FrequentExpense, amount: Minor, to store: Store) {
        // The second tap of a double tap is not a second coffee.
        if let done, done.tileID == expense.id, Date.now.timeIntervalSince(done.at) < 0.8 { return }
        let record = expense.record(amount)
        store.save(record)
        done = Done(recordID: record.id, tileID: expense.id,
                    text: "\(expense.name), \(Money.format(amount, store.book.currency(of: expense.accountID)))", at: .now)
    }

    func undo(in store: Store) {
        guard let done else { return }
        store.delete(record: done.recordID)
        self.done = nil
    }

    func clear() { done = nil }
}

/// What the tiles open. Home shows it: on the Mac a panel covers the view it is attached to, and a card is too small.
@Observable
final class FrequentPanels {
    var choosing: FrequentExpense?
    var adding = false
    var editing: TemplateEditorRequest?
    var deleting: FrequentExpense?
}

struct FrequentPanelsHost: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var panels = FrequentPanels()

    func body(content: Content) -> some View {
        content
            .environment(panels)
            .overlay(alignment: .bottom) { FrequentUndoBar() }
            .entryPanel(isPresented: $panels.adding, height: 700) { FrequentWizard().appAppearance() }
            .entryPanel(item: $panels.editing, height: 640) { TemplateForm(template: $0.template, expenseOnly: true).appAppearance() }
            .entryPanel(item: $panels.choosing, height: 430) { expense in
                FrequentAmount(expense: expense) { other(expense) }.appAppearance()
            }
            .appDialog(item: $panels.deleting, title: { tr("Убрать «\($0.name)»?") }, message: { _ in tr("Удалится шаблон этой траты. Записи останутся.") },
                       choices: { expense in
                           [DialogChoice(title: tr("Убрать"), icon: "trash") { if let id = expense.templateID { store.delete(template: id) } }]
                       })
    }

    private func other(_ expense: FrequentExpense) {
        panels.choosing = nil
        // The panel has to be gone before the record opens over the same place.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            router.newRecord(template: expense.template)
        }
    }
}

/// The tiles inside the «Частые траты» card of Home.
struct FrequentTiles: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(FrequentPanels.self) private var panels

    var body: some View {
        let expenses = store.book.frequentExpenses()
        Group {
            if expenses.isEmpty {
                EmptyHint(title: tr("Частых трат пока нет"), message: tr("Здесь появятся траты, которые вы записываете чаще всего. Можно добавить свою."),
                          icon: "bolt", actionTitle: tr("Добавить свою")) { panels.adding = true }
            } else {
                if GuideTipCard.due(.frequent) { GuideTipCard(tip: .frequent).padding(.bottom, 12) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92, maximum: 180), spacing: 8)], spacing: 8) {
                    ForEach(expenses) { tile($0) }
                    Button { panels.adding = true } label: {
                        face(name: tr("Добавить"), detail: tr("свою"), on: false) {
                            IconBadge(icon: "plus", tint: Palette.accent, size: 38)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Добавить свою трату")
                }
            }
        }
        .sensoryFeedback(.success, trigger: FrequentEntry.shared.done) { _, new in new != nil }
    }

    private func tile(_ expense: FrequentExpense) -> some View {
        let done = FrequentEntry.shared.done?.tileID == expense.id
        let currency = store.book.currency(of: expense.accountID)
        return Button { tap(expense) } label: {
            face(name: expense.name, detail: expense.amount.map { Money.format($0, currency) } ?? tr("разная"), on: done) {
                IconBadge(icon: done ? "checkmark" : expense.icon, tint: done ? Palette.accent : AppColors.color(expense.color), size: 38)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(expense.amount == nil ? "Выбрать сумму" : "Записать расход")
        .contextMenu {
            Button { panels.choosing = expense } label: { Label("Другая сумма", systemImage: "pencil") }
            if let template = store.book.templates.first(where: { $0.id == expense.templateID }) {
                Button { panels.editing = TemplateEditorRequest(template: template) } label: { Label("Изменить", systemImage: "slider.horizontal.3") }
                Button { panels.deleting = expense } label: { Label("Убрать", systemImage: "trash") }
            }
        }
    }

    private func face(name: String, detail: String, on: Bool, @ViewBuilder badge: () -> some View) -> some View {
        VStack(spacing: 3) {
            badge().padding(.bottom, 2)
            Text(name).font(.app(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75).frame(minHeight: 18)
            Text(detail).font(.app(size: 12).monospacedDigit()).foregroundStyle(Palette.note).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 82)
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .background(on ? Palette.accent.opacity(0.16) : Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Palette.accent : .clear, lineWidth: 1.5) }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func tap(_ expense: FrequentExpense) {
        if let amount = expense.amount {
            FrequentEntry.shared.add(expense, amount: amount, to: store)
        } else if expense.usual.isEmpty {
            router.newRecord(template: expense.template)
        } else {
            panels.choosing = expense
        }
    }
}

/// A tile of one's own, step by step like a new expense: the amount, the category, the account and the name.
/// Fixing an existing one stays a single form.
private struct FrequentWizard: View {
    @Environment(Store.self) private var store
    @State private var amountText = ""
    @State private var categoryID: UUID?
    @State private var accountID: UUID?
    @State private var typedName: String?

    private var book: Book { store.book }
    private var category: Category? { book.category(categoryID) }
    private var account: Account? { book.account(accountID) ?? book.sortedAccounts().first }
    private var amount: Minor { Money.parse(amountText) ?? 0 }
    private var name: String { typedName ?? category?.name ?? "" }

    var body: some View {
        let currency = book.currency(of: account?.id)
        WizardScreen(firstTitle: tr("Частая трата"), title: tr("Частая трата"), count: 3, saveTitle: tr("Добавить"),
                     dirty: !amountText.isEmpty || categoryID != nil || typedName != nil,
                     problemTitle: tr("Проверьте трату"),
                     problem: { step in
                         if step == 1, category == nil { return tr("Выберите категорию.") }
                         if step == 2, account == nil { return tr("Выберите счёт.") }
                         if step == 2, name.trimmingCharacters(in: .whitespaces).isEmpty { return tr("Введите название.") }
                         return nil
                     },
                     onSave: save) { step in
            let summary = WizardSummary(text: amount > 0 ? Money.format(amount, currency) : tr("Сумма разная"),
                                        icons: category.map { [($0.icon, $0.color)] } ?? [], note: category?.name ?? "")
            switch step {
            case 0:
                VStack(spacing: 10) {
                    WizardQuestion(tr("Сколько обычно тратите?"), hint: tr("Если сумма каждый раз разная, оставьте ноль."))
                        .padding(.horizontal, 12)
                    WizardAmount(text: $amountText, currency: currency, tint: Palette.expense)
                }
            case 1:
                WizardPageWithSummary { summary } content: {
                    WizardQuestion(tr("Категория"))
                    let pick: (UUID) -> Void = { categoryID = $0 }
                    CategoryTiles(kind: .expense, selected: [categoryID].compactMap { $0 }, onPick: pick, onCreated: pick)
                }
            default:
                WizardPageWithSummary { summary } content: {
                    WizardQuestion(tr("Откуда платим"))
                    AccountTiles(selection: account?.id) { accountID = $0 }
                    WizardCaption(tr("Название плитки"))
                    TextField("Название", text: Binding(get: { name }, set: { typedName = $0 })).card(padding: 14)
                }
            }
        }
    }

    private func save() {
        store.save(RecordTemplate(name: name.trimmingCharacters(in: .whitespaces), amount: amount,
                                  accountID: account?.id, categoryID: categoryID))
    }
}

/// The second tap: the amounts usually paid, or another one.
private struct FrequentAmount: View {
    let expense: FrequentExpense
    let other: () -> Void
    @Environment(Store.self) private var store
    private let close = SheetCloser()

    var body: some View {
        let currency = store.book.currency(of: expense.accountID)
        FormChrome {
            FittedSheet {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        IconBadge(icon: expense.icon, tint: AppColors.color(expense.color), size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Сколько потратили?").font(.app(size: 18, weight: .bold))
                            Text("\(store.book.account(expense.accountID)?.name ?? ""), сегодня").font(.app(size: 13)).foregroundStyle(Palette.note)
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(expense.usual, id: \.self) { amount in
                            Button {
                                FrequentEntry.shared.add(expense, amount: amount, to: store)
                                close()
                            } label: {
                                Text(Money.format(amount, currency))
                                    .font(.app(size: 16, weight: .bold).monospacedDigit())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .padding(.horizontal, 6)
                                    .frame(maxWidth: .infinity, minHeight: 54)
                                    .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Button(action: other) { PrimaryLabel(title: tr("Другая сумма")) }.buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 20)
            }
            .formChrome(expense.name) {
                Button("Отмена") { close() }
            } confirm: {
                EmptyView()
            }
        }
    }
}

/// «Кофе, 18 смн · Отменить» for a few seconds after a tap on a tile.
struct FrequentUndoBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        let entry = FrequentEntry.shared
        ZStack {
            if let done = entry.done {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").font(.app(size: 14, weight: .bold))
                    Text(done.text).font(.app(size: 15, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 8)
                    Button("Отменить") { entry.undo(in: store) }
                        .buttonStyle(.plain)
                        .font(.app(size: 15, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Color(light: 0x1D2926, dark: 0x33413D), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .frame(maxWidth: 480)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: done) {
                    AccessibilityNotification.Announcement(tr("Записано: \(done.text)")).post()
                    try? await Task.sleep(for: .seconds(5))
                    if !Task.isCancelled { entry.clear() }
                }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: entry.done)
    }
}
