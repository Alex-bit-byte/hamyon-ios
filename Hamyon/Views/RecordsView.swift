import SwiftUI

#if os(iOS)
/// Where the magnifier is on its way from the search row to the header.
/// Apart from the screen, so scrolling redraws only the magnifier.
@Observable private final class SearchScroll {
    /// 0 beside the search field, 1 in the header.
    var gone: CGFloat = 0
    /// Its place in the row, which scrolls, and in the header, which does not.
    var row = CGPoint.zero
    var bar = CGPoint.zero
}

private extension CGRect {
    var middle: CGPoint { CGPoint(x: midX, y: midY) }
}

/// The field melts away while the magnifier passes over it.
private struct FadesOnTheWay: ViewModifier {
    let scroll: SearchScroll
    func body(content: Content) -> some View { content.opacity(max(0, 1 - scroll.gone * 1.8)) }
}

/// The round magnifier. It belongs to the header, which is drawn above the list, and stands beside the search field
/// until the list is scrolled.
private struct SearchGlass: View {
    let scroll: SearchScroll
    let action: () -> Void

    static let size: CGFloat = 42

    var body: some View {
        // An arc, to the side first and then up, so it does not run over the title.
        let gone = scroll.row == .zero ? 1 : scroll.gone
        let across = (1 - gone) * (1 - gone), up = 1 - gone * gone
        Button(action: action) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.primary)
                .frame(width: Self.size, height: Self.size)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .offset(x: (scroll.row.x - scroll.bar.x) * across, y: (scroll.row.y - scroll.bar.y) * up)
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).middle } action: { scroll.bar = $0 }
        .accessibilityLabel("Поиск по записям")
        // Beside the field it would only repeat it.
        .accessibilityHidden(scroll.gone < 0.5)
    }
}
#endif

/// The period as a sum: was, came in, went out, left. Without the first line, spending more than the income looks
/// like a mistake when the money was already on the accounts.
private struct PeriodResultCard: View {
    let result: PeriodResult
    let currency: String

    var body: some View {
        VStack(spacing: 8) {
            line(tr("Было"), result.start)
            line(tr("Пришло"), result.income, type: .income)
            line(tr("Ушло"), result.expense, type: .expense)
            if result.other != 0 { line(tr("Счета вне статистики и курс валют"), result.other, sign: true) }
            Divider()
            line(result.isAhead ? tr("Останется") : tr("Осталось"), result.end)
        }
    }

    private func line(_ title: String, _ amount: Minor, type: RecordType? = nil, sign: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.app(.subheadline)).foregroundStyle(Palette.note)
            Spacer()
            if sign {
                Text(Money.format(amount, currency, sign: true)).font(.app(.body).weight(.semibold).monospacedDigit()).lineLimit(1)
            } else {
                MoneyText(amount: amount, currency: currency, type: type)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// All records of the period, by day, with search and a filter.
struct RecordsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var period = Period(mode: AppSettings.shared.recordsPeriod)
    @State private var filter = RecordFilter()
    @State private var search = ""
    #if os(iOS)
    @FocusState private var searching: Bool
    @State private var searchScroll = SearchScroll()
    #endif
    @State private var editingFilter = false
    @State private var deleting: Record?
    /// The month as a calendar of days instead of one long list.
    @State private var showingCalendar = false
    @State private var selectedDay: Date?
    @State private var paywall: PlusFeature?

    private var book: Book { store.book }

    private var records: [Record] {
        var current = filter
        current.range = period.range
        current.text = search
        current.searchAmounts = Entitlements.shared.isPlus
        return book.records(matching: current)
    }

    private var searchPrompt: String {
        tr("Поиск по записям")
    }

    /// The text is a number and the subscription is off: say that searching by amount needs it.
    private var showsAmountHint: Bool {
        !Entitlements.shared.isPlus && Money.parse(search.trimmingCharacters(in: .whitespaces)).map { $0 > 0 } == true
    }

    var body: some View {
        let records = records
        let allDays = book.groupedByDay(records)
        let latest = book.records.lazy.map(\.date).max()
        let days = showingCalendar && selectedDay != nil ? allDays.filter { $0.day == selectedDay } : allDays
        ScrollViewReader { list in
            List {
                #if os(macOS)
                // The system search field leaves a gap on the first layout, so the Mac gets its own, in the list.
                ListSection {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Palette.note)
                        TextField(searchPrompt, text: $search)
                            .textFieldStyle(.plain)
                        if !search.isEmpty {
                            Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.note) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(tr("Очистить поиск"))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.cardBackground, in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.cardStroke) }
                    .frame(maxWidth: 380)
                    .frame(maxWidth: .infinity)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
                #endif
                if showsAmountHint {
                    ListSection {
                        Button { paywall = .amountSearch } label: {
                            Label("Поиск по сумме — по подписке", systemImage: "lock.fill")
                        }
                        .foregroundStyle(Palette.accent)
                    }
                    .cardRows()
                }
                ListSection {
                    #if os(iOS)
                    searchRow
                    #endif
                    // The calendar has the month and its arrows in its own card.
                    if !showingCalendar {
                        PeriodBar(period: $period, latest: latest)
                            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    }
                }
                ListSection {
                    Group {
                        // A part of the records does not add up to a balance: a search or a filter shows only its own sums.
                        if filter.isNarrowed || !search.trimmingCharacters(in: .whitespaces).isEmpty {
                            summary(records)
                        } else {
                            PeriodResultCard(result: book.result(in: period.range), currency: book.baseCurrency)
                        }
                    }
                    .id(Self.summaryID)
                }
                .cardRows()
                if showingCalendar {
                    ListSection {
                        MonthCalendar(month: $period, hasNext: period.hasNext(latest: latest), records: records, book: book, selected: $selectedDay)
                            .guideMark(.days)
                    }
                    .cardRows()
                }
                // Under the calendar, on every device, so the month stays in one place with or without records.
                if days.isEmpty {
                    ListSection {
                        EmptyHint(
                            title: book.records.isEmpty ? tr("Записей пока нет") : tr("Ничего не найдено"),
                            message: book.records.isEmpty
                                ? tr("Каждая трата и каждый доход попадают сюда, по дням.")
                                : tr("В этом периоде нет записей, подходящих под поиск и фильтр."),
                            icon: book.records.isEmpty ? "square.and.pencil" : "magnifyingglass",
                            actionTitle: book.records.isEmpty ? tr("Новая запись") : nil,
                            action: book.records.isEmpty ? { router.newRecord() } : nil
                        )
                    }
                    .cardRows()
                }
                if !days.isEmpty, GuideTipCard.due(.records) {
                    ListSection { GuideTipCard(tip: .records) }.cardRows()
                }
                ForEach(days, id: \.day) { day in
                    ListSection {
                        ForEach(day.records) { record in
                            Button { router.open(record, in: book) } label: { RecordRow(record: record, book: book) }
                                .buttonStyle(.plain)
                                .contextMenu { menu(for: record) }
                                .swipeActions(edge: .trailing) {
                                    // Not a destructive role: the list would take the row away before the answer,
                                    // and with the record still in the data the next swipe crashed it.
                                    Button { deleting = record } label: { Label("Удалить", systemImage: "trash") }
                                        .tint(Palette.expense)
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
                        .font(.app(.subheadline).weight(.semibold))
                    }
                    .cardRows()
                }
            }
            .appListStyle()
            #if os(iOS)
            .contentMargins(.top, 0, for: .scrollContent)
            // What the list scrolls to stops this far from the header; the search row gives the same amount back.
            .safeAreaPadding(.top, 6)
            .scrollDismissesKeyboard(.immediately)
            // The row is about 52 points tall: by the time it is under the header the magnifier is in its place there.
            .onScrollGeometryChange(for: CGFloat.self) { min(1, max(0, ($0.contentOffset.y + $0.contentInsets.top) / 52)) } action: { _, gone in
                searchScroll.gone = gone
            }
            #endif
            .screenTitle(tr("Записи"), ownCenter: true)
            .guideScreen(.records)
            // The guide shows the calendar itself, not only its button.
            .onChange(of: Guide.shared.step) { _, step in
                guard step == .days, !showingCalendar else { return }
                showingCalendar = true
                if period.mode != .month { period = Period(mode: .month, anchor: .now) }
            }
            #if os(iOS)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    SearchGlass(scroll: searchScroll) {
                        guard searchScroll.gone > 0 else { searching = true; return }
                        withAnimation { list.scrollTo(Self.searchID, anchor: .top) }
                        // The field exists again only once the list is back at the top.
                        Task { try? await Task.sleep(for: .milliseconds(400)); searching = true }
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
            #endif
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button {
                        showingCalendar.toggle()
                        selectedDay = nil
                        // The calendar shows one month.
                        if showingCalendar, period.mode != .month { period = Period(mode: .month, anchor: .now) }
                    } label: {
                        Label(showingCalendar ? "Списком" : "Календарь", systemImage: showingCalendar ? "list.bullet" : "calendar")
                    }
                }
                ToolbarItem(placement: .automatic) {
                    Button { editingFilter = true } label: {
                        Label("Фильтр", systemImage: filter.isNarrowed ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .addRecordButton()
            .onChange(of: period) { selectedDay = nil }
            #if os(iOS)
            // The calendar opens with the sums right under the header, so the whole month is in sight.
            .onChange(of: showingCalendar) { _, shown in
                guard shown else { return }
                Task {
                    // The calendar has to be in the list first, or a short month has nowhere to scroll.
                    try? await Task.sleep(for: .milliseconds(50))
                    withAnimation { list.scrollTo(Self.summaryID, anchor: .top) }
                }
            }
            #endif
            .paywall($paywall)
            .entryPanel(isPresented: $editingFilter, height: 680) {
                FilterForm(filter: $filter).appAppearance()
            }
            .appDialog(item: $deleting, title: { _ in tr("Удалить запись?") }, message: { tr("Баланс счёта пересчитается.") + book.deletionNote(for: [$0.id]) }) { record in
                [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(record: record.id) }]
            }
        }
    }

    private static let summaryID = "summary"

    #if os(iOS)
    private static let searchID = "search"

    /// The field, with room on its left for the magnifier that the header draws there.
    private var searchRow: some View {
        HStack(spacing: 10) {
            Color.clear
                .frame(width: SearchGlass.size, height: SearchGlass.size)
                .contentShape(Circle())
                .onTapGesture { searching = true }
                .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).middle } action: { searchScroll.row = $0 }
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                TextField(searchPrompt, text: $search)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .accessibilityAddTraits(.isSearchField)
                if searching || !search.isEmpty {
                    Button { search = ""; searching = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.note)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Закрыть поиск")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: SearchGlass.size)
            .background(Color.primary.opacity(0.07), in: Capsule())
            .modifier(FadesOnTheWay(scroll: searchScroll))
            .contentShape(Capsule())
            .onTapGesture { searching = true }
        }
        .id(Self.searchID)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 10, trailing: 0))
    }
    #endif

    private func summary(_ records: [Record]) -> some View {
        let income = records.filter { $0.type == .income }.reduce(Minor(0)) { $0 + book.inBase($1) }
        let expense = records.filter { $0.type == .expense }.reduce(Minor(0)) { $0 + book.inBase($1) }
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Доходы").font(.app(.caption)).foregroundStyle(Palette.note)
                MoneyText(amount: income, currency: book.baseCurrency, type: .income)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Расходы").font(.app(.caption)).foregroundStyle(Palette.note)
                MoneyText(amount: expense, currency: book.baseCurrency, type: .expense)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("Итого").font(.app(.caption)).foregroundStyle(Palette.note)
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
                ListSection(tr("Тип")) {
                    ForEach(RecordType.allCases) { type in
                        toggleRow(type.title, icon: type.icon, tint: type.tint, on: draft.types.contains(type)) {
                            draft.types.formSymmetricDifference([type])
                        }
                    }
                }
                .cardRows()
                ListSection(tr("Счета")) {
                    ForEach(book.sortedAccounts(includeArchived: true)) { account in
                        toggleRow(account.name, icon: account.kind.icon, tint: AppColors.color(account.color), on: draft.accountIDs.contains(account.id)) {
                            draft.accountIDs.formSymmetricDifference([account.id])
                        }
                    }
                }
                .cardRows()
                ListSection(tr("Категории")) {
                    ForEach(book.topCategories(.expense) + book.topCategories(.income)) { category in
                        toggleRow(category.name, icon: category.icon, tint: AppColors.color(category.color), on: draft.categoryIDs.contains(category.id)) {
                            draft.categoryIDs.formSymmetricDifference([category.id])
                        }
                    }
                }
                .cardRows()
                if !book.labels.isEmpty {
                    ListSection(tr("Метки")) {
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
            .formChrome(tr("Фильтр")) {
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
                    .foregroundStyle(on ? Palette.accent : Palette.note)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One month as a grid of days, Monday first: what came in and went out each day. A tap shows that day's records.
struct MonthCalendar: View {
    @Binding var month: Period
    let hasNext: Bool
    let records: [Record]
    let book: Book
    @Binding var selected: Date?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
    static var weekdays: [String] { [tr("Пн"), tr("Вт"), tr("Ср"), tr("Чт"), tr("Пт"), tr("Сб"), tr("Вс")] }

    var body: some View {
        let calendar = AppCalendar.current
        let range = month.range
        let firstWeekday = (calendar.component(.weekday, from: range.start) + 5) % 7 // Monday is 0
        let dayCount = range.days
        let totals = dailyTotals()
        VStack(spacing: 12) {
            MonthHeader(month: $month, hasNext: hasNext)
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(Self.weekdays, id: \.self) { Text($0).font(.app(.caption).weight(.semibold)).foregroundStyle(Palette.note) }
                // Blanks get negative ids, so they never clash with the days in the same grid.
                ForEach(-firstWeekday..<0, id: \.self) { _ in Color.clear.frame(height: 66) }
                ForEach(0..<dayCount, id: \.self) { offset in
                    let day = calendar.date(byAdding: .day, value: offset, to: range.start) ?? range.start
                    cell(day: day, number: offset + 1, totals: totals[day] ?? (0, 0))
                }
            }
            if selected != nil {
                Button("Показать весь месяц") { selected = nil }
                    .font(.app(.footnote).weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent)
            }
        }
        .padding(.vertical, 4)
    }

    /// Income and expense per day in the base currency; transfers left out.
    private func dailyTotals() -> [Date: (income: Minor, expense: Minor)] {
        var result: [Date: (income: Minor, expense: Minor)] = [:]
        for record in records where record.type != .transfer {
            let value = book.inBase(record)
            var day = result[record.date.startOfDay] ?? (0, 0)
            if record.type == .income { day.income += value } else { day.expense += value }
            result[record.date.startOfDay] = day
        }
        return result
    }

    private func cell(day: Date, number: Int, totals: (income: Minor, expense: Minor)) -> some View {
        let isSelected = selected == day
        let isToday = AppCalendar.current.isDateInToday(day)
        return Button { selected = isSelected ? nil : day } label: {
            VStack(spacing: 2) {
                Text("\(number)")
                    .font(.app(.callout).weight(isToday ? .bold : .medium))
                    .foregroundStyle(isToday ? Palette.accent : .primary)
                Text(totals.income > 0 ? "+" + Money.compact(totals.income) : " ")
                    .font(.app(size: 11, weight: .semibold)).foregroundStyle(Palette.income)
                Text(totals.expense > 0 ? "−" + Money.compact(totals.expense) : " ")
                    .font(.app(size: 11, weight: .semibold)).foregroundStyle(Palette.expense)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .frame(maxWidth: .infinity, minHeight: 66)
            .background(isSelected ? Palette.accent.opacity(0.2) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                if isToday { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.accent.opacity(0.6)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility(day: day, totals: totals))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func accessibility(day: Date, totals: (income: Minor, expense: Minor)) -> String {
        var parts = [day.dayTitle]
        if totals.income > 0 { parts.append(tr("пришло \(Money.format(totals.income, book.baseCurrency))")) }
        if totals.expense > 0 { parts.append(tr("ушло \(Money.format(totals.expense, book.baseCurrency))")) }
        return parts.joined(separator: ", ")
    }
}
