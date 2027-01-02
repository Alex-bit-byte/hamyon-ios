import StoreKit
import SwiftUI

/// Everything adjustable in one list, behind the gear on the home screen.
struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var editingWidgets = false
    @State private var showingPlus = false
    @State private var openingStore = false
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview

    private var remindersLine: String {
        let settings = ReminderSettings.shared
        let on = [settings.payments, settings.debts, settings.budgets, settings.loans].filter { $0 }.count
        return on == 0 ? tr("Выключены") : tr("\(on) из 4")
    }

    var body: some View {
        let book = store.book
        List {
            if CloudSync.shared.isAvailable {
                ListSection {
                    NavigationLink { ProfileView() } label: { ProfileRow() }
                }
                .cardRows()
            }
            ListSection {
                Button { showingPlus = true } label: {
                    label(tr("Hamyon Плюс"), "star.fill", AppColors.color(8), detail: Entitlements.shared.isPlus ? tr("Подключён") : nil)
                }
                .buttonStyle(.plain)
            }
            .cardRows()
            ListSection {
                row(tr("Общие"), "slider.horizontal.3", AppColors.color(1)) { GeneralSettings() }
                Button { editingWidgets = true } label: { label(tr("Главная"), "rectangle.3.group.fill", AppColors.color(2), detail: tr("Виджеты")) }
                    .buttonStyle(.plain)
                row(tr("Язык"), "globe", AppColors.color(4), detail: Language.shared.current.title) { LanguageSettings() }
                row(tr("Тема"), "paintpalette.fill", AppTheme.shared.shownColor.accent, detail: AppTheme.shared.shownColor.title) { ThemeForm().navigationTitle(tr("Тема")).inlineTitle() }
                #if os(iOS)
                row(tr("Быстрый доступ"), "hand.tap.fill", AppColors.color(2)) { QuickAccessSettings() }
                #endif
            }
            .cardRows()
            ListSection {
                row(tr("Счета"), "wallet.bifold.fill", AppColors.color(0), detail: "\(book.accounts.count)") { AccountsManager() }
                row(tr("Валюты"), "dollarsign.arrow.circlepath", AppColors.color(4), detail: book.baseCurrency) { CurrenciesManager() }
                row(tr("Категории"), "square.grid.2x2.fill", AppColors.color(1), detail: "\(book.categories.filter { $0.parentID == nil }.count)") { CategoriesManager() }
                row(tr("Метки"), "tag.fill", AppColors.color(3), detail: book.labels.isEmpty ? nil : "\(book.labels.count)") { LabelsManager() }
                row(tr("Шаблоны"), "doc.on.doc.fill", AppColors.color(6), detail: book.templates.isEmpty ? nil : "\(book.templates.count)") { TemplatesManager() }
            }
            .cardRows()
            ListSection {
                row(tr("Уведомления"), "bell.badge.fill", AppColors.color(5), detail: remindersLine) { RemindersForm() }
                row(tr("Безопасность"), "lock.fill", AppColors.color(7), detail: AppSettings.shared.requireUnlock ? tr("Включена") : tr("Выключена")) { SecuritySettings() }
                row(tr("Данные"), "externaldrive.fill", AppColors.color(9)) { DataManager() }
                row(tr("О приложении"), "info.circle.fill", AppColors.color(4), detail: AppUpdate.shared.release == nil ? nil : tr("Есть обновление")) { AboutView() }
            }
            .cardRows()
            ListSection {
                link(tr("Поддержка"), "questionmark.bubble.fill", AppColors.color(2), to: LegalLinks.support)
                link(tr("Мы в Telegram"), "paperplane.fill", AppColors.color(6), to: LegalLinks.telegram)
                Button(action: rate) { label(tr("Оценить нас"), "heart.fill", AppColors.color(5)) }
                    .buttonStyle(.plain)
                    .disabled(openingStore)
            }
            .cardRows()
            #if DEBUG
            ListSection {
                @Bindable var entitlements = Entitlements.shared
                Toggle(isOn: $entitlements.debugPlus) { label(tr("Плюс без покупки"), "hammer.fill", AppColors.color(8)) }
            } header: {
                Text("Для разработки")
            } footer: {
                Text("Переключатель есть только в сборках для проверки. Показывает приложение с подпиской и без неё.")
            }
            .cardRows()
            #endif
        }
        .appListStyle()
        .navigationTitle(tr("Настройки"))
        .inlineTitle()
        .entryPanel(isPresented: $editingWidgets, height: 600) {
            WidgetSettings().appAppearance()
        }
        .sheet(isPresented: $showingPlus) { PaywallView(feature: nil).appAppearance() }
    }

    /// The page of the app in the App Store; before the app is there, Apple's window with the stars.
    private func rate() {
        openingStore = true
        Task {
            if let page = await AppUpdate.shared.reviewPage() { openURL(page) } else { requestReview() }
            // The window that comes by itself has nothing more to ask for now.
            ReviewMoment.shared.asked()
            openingStore = false
        }
    }

    /// A page outside the app. Without an address users do not see the row; a build for checking shows that it is waiting.
    @ViewBuilder
    private func link(_ title: String, _ icon: String, _ tint: Color, to url: URL?) -> some View {
        if let url {
            Button { openURL(url) } label: { label(title, icon, tint) }.buttonStyle(.plain)
        } else {
            #if DEBUG
            label(title, icon, tint, detail: "ждёт адреса")
            #endif
        }
    }

    private func row<Destination: View>(_ title: String, _ icon: String, _ tint: Color, detail: String? = nil,
                                        @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink { destination() } label: { label(title, icon, tint, detail: detail) }
    }

    /// Solid icons with no plate: the coloured circles belong to categories and accounts.
    private func label(_ title: String, _ icon: String, _ tint: Color, detail: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.app(size: 19, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            if let detail { Text(detail).foregroundStyle(Palette.note) }
        }
        .contentShape(Rectangle())
    }
}

/// Amounts and the periods the main screens open with.
struct GeneralSettings: View {
    var body: some View {
        @Bindable var settings = AppSettings.shared
        Form {
            ListSection {
                Toggle("Копейки в суммах", isOn: $settings.showDecimals)
            } footer: {
                Text("Выключите, чтобы суммы показывались целыми: 1 500 вместо 1 500,50. Данные не меняются.")
            }
            .cardRows()
            ListSection {
                Picker("Статистика", selection: $settings.statisticsPeriod) {
                    ForEach(AppSettings.periodChoices) { Text($0.title).tag($0) }
                }
                Picker("Записи", selection: $settings.recordsPeriod) {
                    ForEach(AppSettings.periodChoices) { Text($0.title).tag($0) }
                }
            } header: {
                Text("Период по умолчанию")
            } footer: {
                Text("С этим периодом экраны открываются при следующем запуске.")
            }
            .cardRows()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(tr("Общие"))
        .inlineTitle()
    }
}

/// Face ID, Touch ID or the device passcode when the app opens.
struct SecuritySettings: View {
    @State private var message: String?

    var body: some View {
        @Bindable var settings = AppSettings.shared
        Form {
            ListSection {
                Toggle("Требовать вход при запуске", isOn: Binding(
                    get: { settings.requireUnlock },
                    set: { enable in
                        if enable, AppLock.available() == nil {
                            message = tr("На устройстве не настроен код-пароль. Задайте его в настройках системы, чтобы защитить Hamyon.")
                        } else {
                            settings.requireUnlock = enable
                        }
                    }
                ))
            } footer: {
                Text("Hamyon открывается по \(AppLock.available() ?? tr("коду устройства")), в том числе после возвращения из фона. Отдельный пароль приложения не нужен.")
            }
            .cardRows()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(tr("Безопасность"))
        .inlineTitle()
        .alert(tr("Безопасность"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(tr("Понятно"), role: .cancel) {}
        } message: { Text(message ?? "") }
    }
}

/// What is coming: the reminders Hamyon will send in the next weeks.
struct NotificationsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    private let inbox = NoticeInbox.shared

    private func days(of notices: [Notice]) -> [(day: Date, notices: [Notice])] {
        let calendar = AppCalendar.current
        return Dictionary(grouping: notices) { calendar.startOfDay(for: $0.date) }
            .map { (day: $0.key, notices: $0.value.sorted { $0.date < $1.date }) }
            .sorted { $0.day > $1.day }
    }

    private func heading(for day: Date) -> String {
        let calendar = AppCalendar.current
        let raw = day.formatted(.dateTime.day().month(.wide).weekday(.wide).locale(Language.shared.locale))
        let text = raw.prefix(1).uppercased() + raw.dropFirst()
        if calendar.isDateInToday(day) { return tr("Сегодня") + ", " + raw }
        if calendar.isDateInTomorrow(day) { return tr("Завтра") + ", " + raw }
        return text
    }

    private func icon(for target: NoticeTarget) -> String {
        switch target {
        case .payment: return "calendar.badge.clock"
        case .loan: return "percent"
        case .debt: return "person.2.fill"
        case .budget: return "gauge.with.dots.needle.33percent"
        }
    }

    var body: some View {
        let notices = inbox.list
        List {
            ListSection {
                NavigationLink { RemindersForm() } label: { Label("Настроить уведомления", systemImage: "gear") }
            }
            .cardRows()
            if notices.isEmpty {
                ListSection {
                    EmptyHint(title: tr("Пока ничего"), message: tr("Напоминания появятся здесь в назначенный день и время. Смахните влево, чтобы убрать."), icon: "bell")
                }
                .cardRows()
            } else {
                ForEach(days(of: notices), id: \.day) { group in
                    ListSection {
                        ForEach(group.notices, id: \.id) { notice in
                            Button { router.open(notice.target) } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: icon(for: notice.target))
                                        .foregroundStyle(Palette.accent)
                                        .frame(width: 22)
                                    VStack(alignment: .leading, spacing: 3) {
                                        // Notices saved by earlier builds have a plain space there: the sign went to the next line alone.
                                        Text(notice.title.replacingOccurrences(of: " %", with: "\u{A0}%")).fontWeight(.semibold).foregroundStyle(.primary)
                                        // The time stands by the second line, so the title has the whole width of the card.
                                        HStack(alignment: .lastTextBaseline, spacing: 8) {
                                            Text(notice.body).font(.app(.subheadline))
                                            Spacer(minLength: 0)
                                            Text(notice.date.formatted(.dateTime.hour().minute().locale(Language.shared.locale)))
                                                .font(.app(.caption)).fixedSize()
                                        }
                                        .foregroundStyle(Palette.note)
                                    }
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { inbox.dismiss(notice.id) } label: { Label("Удалить", systemImage: "trash") }
                                    .tint(Palette.expense)
                            }
                        }
                    } header: {
                        Text(heading(for: group.day))
                    }
                    .cardRows()
                }
            }
        }
        .appListStyle()
        .navigationTitle(tr("Уведомления"))
        .inlineTitle()
        .onAppear { inbox.sync(store.book) }
        .toolbar {
            if !notices.isEmpty {
                ToolbarItem(placement: .primaryAction) { Button("Очистить") { inbox.dismissAll() } }
            }
        }
    }
}

/// The bell and the gear at the top of the home screen.
struct HomeToolbar: ToolbarContent {
    @Environment(Store.self) private var store
    /// White icons while the coloured panel of the home screen is under them.
    var onColor = false

    var body: some ToolbarContent {
        #if os(iOS)
        // Own capsule: the system one cannot be made smaller, and these are 20 % under its size.
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 0) { buttons }
                .buttonStyle(.plain)
                .font(.system(size: 16, weight: .medium))
                .padding(.horizontal, 4)
                .glassEffect(.regular.interactive(), in: Capsule())
        }
        .sharedBackgroundVisibility(.hidden)
        #else
        ToolbarItemGroup(placement: .automatic) { buttons }
        #endif
    }

    @ViewBuilder private var buttons: some View {
        Button { Privacy.shared.hidden.toggle() } label: { icon(Privacy.shared.hidden ? "eye.slash" : "eye") }
            .accessibilityLabel(Privacy.shared.hidden ? "Показать суммы" : "Скрыть суммы")
        NavigationLink { NotificationsView() } label: {
            icon("bell", dot: hasSoon)
        }
        .accessibilityLabel("Уведомления")
        NavigationLink { SettingsView() } label: { icon("gear") }
            .accessibilityLabel("Настройки")
    }

    private func icon(_ name: String, dot: Bool = false) -> some View {
        Image(systemName: name)
            .foregroundStyle(ink)
            .overlay(alignment: .topTrailing) {
                if dot { Circle().fill(.red).frame(width: 7, height: 7).offset(x: 2, y: -2) }
            }
            #if os(iOS)
            .frame(width: 42, height: 35)
            .contentShape(Rectangle())
            #endif
    }

    private var ink: Color { onColor ? .white : .primary }

    /// Something has arrived and has not been swiped away.
    private var hasSoon: Bool { !NoticeInbox.shared.arrived.isEmpty }
}
