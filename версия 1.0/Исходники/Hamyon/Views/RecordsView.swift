import SwiftUI

/// All records of the period, by day, with search and a filter.
struct RecordsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var period = Period(mode: .month)
    @State private var filter = RecordFilter()
    @State private var search = ""
    @State private var editingFilter = false
    @State private var deleting: Record?

    private var book: Book { store.book }

    private var records: [Record] {
        var current = filter
        current.range = period.range
        current.text = search
        return book.records(matching: current)
    }

    var body: some View {
        let records = records
        let days = book.groupedByDay(records)
        List {
            Section {
                PeriodBar(period: $period)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            Section {
                summary(records)
            }
            .cardRows()
            if days.isEmpty {
                Section {
                    EmptyHint(
                        title: book.records.isEmpty ? "Записей пока нет" : "Ничего не найдено",
                        message: book.records.isEmpty
                            ? "Каждая трата и каждый доход попадают сюда, по дням."
                            : "В этом периоде нет записей, подходящих под поиск и фильтр.",
                        icon: book.records.isEmpty ? "square.and.pencil" : "magnifyingglass",
                        actionTitle: book.records.isEmpty ? "Новая запись" : nil,
                        action: book.records.isEmpty ? { router.newRecord() } : nil
                    )
                }
                .cardRows()
            }
            ForEach(days, id: \.day) { day in
                Section {
                    ForEach(day.records) { record in
                        Button { router.edit(record) } label: { RecordRow(record: record, book: book) }
                            .buttonStyle(.plain)
                            .contextMenu { menu(for: record) }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { deleting = record } label: { Label("Удалить", systemImage: "trash") }
                                Button { store.duplicate(record: record.id) } label: { Label("Копия", systemImage: "plus.square.on.square") }
                                    .tint(Palette.balance)
                            }
                    }
                } header: {
                    HStack {
                        Text(day.day.dayTitle)
                        Spacer()
                        let net = book.net(day.records)
                        if net != 0 { Text(Money.format(net, book.baseCurrency, sign: true)).monospacedDigit() }
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .cardRows()
            }
        }
        .appListStyle()
        .searchable(text: $search, prompt: "Заметка, получатель, категория")
        .navigationTitle("Записи")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { editingFilter = true } label: {
                    Label("Фильтр", systemImage: filter.isNarrowed ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
            }
        }
        .addRecordButton()
        .entryPanel(isPresented: $editingFilter, height: 680) {
            FilterForm(filter: $filter).appAppearance()
        }
        .appDialog(item: $deleting, title: { _ in "Удалить запись?" }, message: { _ in "Баланс счёта пересчитается." }) { record in
            [DialogChoice(title: "Удалить", icon: "trash") { store.delete(record: record.id) }]
        }
    }

    private func summary(_ records: [Record]) -> some View {
        let income = records.filter { $0.type == .income }.reduce(Minor(0)) { $0 + book.toBase($1.amount, book.currency(of: $1.accountID)) }
        let expense = records.filter { $0.type == .expense }.reduce(Minor(0)) { $0 + book.toBase($1.amount, book.currency(of: $1.accountID)) }
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Доходы").font(.caption).foregroundStyle(.secondary)
                MoneyText(amount: income, currency: book.baseCurrency, type: .income)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Расходы").font(.caption).foregroundStyle(.secondary)
                MoneyText(amount: expense, currency: book.baseCurrency, type: .expense)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("Итого").font(.caption).foregroundStyle(.secondary)
                MoneyText(amount: income - expense, currency: book.baseCurrency)
            }
        }
    }

    @ViewBuilder private func menu(for record: Record) -> some View {
        Button { router.edit(record) } label: { Label("Изменить", systemImage: "pencil") }
        Button { store.duplicate(record: record.id) } label: { Label("Создать копию", systemImage: "plus.square.on.square") }
        Button(role: .destructive) { deleting = record } label: { Label("Удалить", systemImage: "trash") }
    }
}

/// Which accounts, categories, labels and types the records list shows.
struct FilterForm: View {
    @Binding var filter: RecordFilter
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var draft = RecordFilter()

    private var book: Book { store.book }

    var body: some View {
        FormChrome {
            Form {
                Section("Тип") {
                    ForEach(RecordType.allCases) { type in
                        toggleRow(type.title, icon: type.icon, tint: type.tint, on: draft.types.contains(type)) {
                            draft.types.formSymmetricDifference([type])
                        }
                    }
                }
                .cardRows()
                Section("Счета") {
                    ForEach(book.sortedAccounts(includeArchived: true)) { account in
                        toggleRow(account.name, icon: account.kind.icon, tint: AppColors.color(account.color), on: draft.accountIDs.contains(account.id)) {
                            draft.accountIDs.formSymmetricDifference([account.id])
                        }
                    }
                }
                .cardRows()
                Section("Категории") {
                    ForEach(book.topCategories(.expense) + book.topCategories(.income)) { category in
                        toggleRow(category.name, icon: category.icon, tint: AppColors.color(category.color), on: draft.categoryIDs.contains(category.id)) {
                            draft.categoryIDs.formSymmetricDifference([category.id])
                        }
                    }
                }
                .cardRows()
                if !book.labels.isEmpty {
                    Section("Метки") {
                        ForEach(book.labels) { label in
                            toggleRow(label.name, icon: "tag.fill", tint: AppColors.color(label.color), on: draft.labelIDs.contains(label.id)) {
                                draft.labelIDs.formSymmetricDifference([label.id])
                            }
                        }
                    }
                    .cardRows()
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome("Фильтр") {
                Button("Сбросить") { filter = RecordFilter(); close() }
            } confirm: {
                Button("Показать") { filter = draft; close() }
            }
            .onAppear { draft = filter }
        }
    }

    private func toggleRow(_ title: String, icon: String, tint: Color, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconBadge(icon: icon, tint: tint, size: 28)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? Palette.accent : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
