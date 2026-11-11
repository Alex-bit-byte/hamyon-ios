import SwiftUI

/// Everything adjustable in one list, behind the gear on the home screen.
struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var editingWidgets = false

    private var remindersLine: String {
        let settings = ReminderSettings.shared
        let on = [settings.payments, settings.debts, settings.budgets, settings.loans].filter { $0 }.count
        return on == 0 ? "Выключены" : "\(on) из 4"
    }

    var body: some View {
        let book = store.book
        List {
            Section {
                row("Общие", "slider.horizontal.3", AppColors.color(1)) { GeneralSettings() }
                Button { editingWidgets = true } label: { label("Главная", "rectangle.3.group.fill", AppColors.color(2), detail: "Виджеты") }
                    .buttonStyle(.plain)
                row("Тема", "paintpalette.fill", AppTheme.shared.color.accent, detail: AppTheme.shared.color.title) { ThemeForm().navigationTitle("Тема").inlineTitle() }
            }
            .cardRows()
            Section {
                row("Счета", "wallet.bifold.fill", AppColors.color(0), detail: "\(book.accounts.count)") { AccountsManager() }
                row("Валюты", "dollarsign.arrow.circlepath", AppColors.color(4), detail: book.baseCurrency) { CurrenciesManager() }
                row("Категории", "square.grid.2x2.fill", AppColors.color(1), detail: "\(book.categories.filter { $0.parentID == nil }.count)") { CategoriesManager() }
                row("Метки", "tag.fill", AppColors.color(3), detail: book.labels.isEmpty ? nil : "\(book.labels.count)") { LabelsManager() }
                row("Шаблоны", "doc.on.doc.fill", AppColors.color(6), detail: book.templates.isEmpty ? nil : "\(book.templates.count)") { TemplatesManager() }
            }
            .cardRows()
            Section {
                row("Уведомления", "bell.badge.fill", AppColors.color(5), detail: remindersLine) { RemindersForm() }
                row("Безопасность", "lock.fill", AppColors.color(7), detail: AppSettings.shared.requireUnlock ? "Включена" : "Выключена") { SecuritySettings() }
                row("Данные", "externaldrive.fill", AppColors.color(9)) { DataManager() }
            }
            .cardRows()
        }
        .appListStyle()
        .navigationTitle("Настройки")
        .inlineTitle()
        .entryPanel(isPresented: $editingWidgets, height: 600) {
            WidgetSettings().appAppearance()
        }
    }

    private func row<Destination: View>(_ title: String, _ icon: String, _ tint: Color, detail: String? = nil,
                                        @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink { destination() } label: { label(title, icon, tint, detail: detail) }
    }

    private func label(_ title: String, _ icon: String, _ tint: Color, detail: String? = nil) -> some View {
        HStack(spacing: 12) {
            IconBadge(icon: icon, tint: tint, size: 30)
            Text(title)
            Spacer()
            if let detail { Text(detail).foregroundStyle(.secondary) }
        }
        .contentShape(Rectangle())
    }
}

/// Amounts and the periods the main screens open with.
struct GeneralSettings: View {
    var body: some View {
        @Bindable var settings = AppSettings.shared
        Form {
            Section {
                Toggle("Копейки в суммах", isOn: $settings.showDecimals)
            } footer: {
                Text("Выключите, чтобы суммы показывались целыми: 1 500 вместо 1 500,50. Данные не меняются.")
            }
            .cardRows()
            Section {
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
        .navigationTitle("Общие")
        .inlineTitle()
    }
}

/// Face ID, Touch ID or the device passcode when the app opens.
struct SecuritySettings: View {
    @State private var message: String?

    var body: some View {
        @Bindable var settings = AppSettings.shared
        Form {
            Section {
                Toggle("Требовать вход при запуске", isOn: Binding(
                    get: { settings.requireUnlock },
                    set: { enable in
                        if enable, AppLock.available() == nil {
                            message = "На устройстве не настроен код-пароль. Задайте его в настройках системы, чтобы защитить Hamyon."
                        } else {
                            settings.requireUnlock = enable
                        }
                    }
                ))
            } footer: {
                Text("Hamyon открывается по \(AppLock.available() ?? "коду устройства"), в том числе после возвращения из фона. Отдельный пароль приложения не нужен.")
            }
            .cardRows()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle("Безопасность")
        .inlineTitle()
        .alert("Безопасность", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("Понятно", role: .cancel) {}
        } message: { Text(message ?? "") }
    }
}

/// What is coming: the reminders Hamyon will send in the next weeks.
struct NotificationsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let settings = ReminderSettings.shared
        let notices = Reminders.notices(for: store.book, payments: settings.payments, debts: settings.debts, loans: settings.loans)
        List {
            Section {
                NavigationLink { RemindersForm() } label: { Label("Настроить уведомления", systemImage: "gearshape") }
            }
            .cardRows()
            if notices.isEmpty {
                Section {
                    EmptyHint(title: "Пока ничего", message: "Здесь появятся напоминания о плановых платежах и сроках долгов.", icon: "bell")
                }
                .cardRows()
            } else {
                Section {
                    ForEach(notices, id: \.id) { notice in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(notice.title).fontWeight(.semibold)
                                Spacer()
                                Text(notice.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "ru_RU"))))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(notice.body).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("Ближайшие")
                }
                .cardRows()
            }
        }
        .appListStyle()
        .navigationTitle("Уведомления")
        .inlineTitle()
    }
}

/// The bell and the gear at the top of the home screen.
struct HomeToolbar: ToolbarContent {
    @Environment(Store.self) private var store

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: placement) {
            NavigationLink { NotificationsView() } label: {
                Image(systemName: hasSoon ? "bell.badge.fill" : "bell")
            }
            .accessibilityLabel("Уведомления")
            NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                .accessibilityLabel("Настройки")
        }
    }

    private var placement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }

    /// A reminder due within two days.
    private var hasSoon: Bool {
        let settings = ReminderSettings.shared
        let soon = Date.now.addingTimeInterval(2 * 86_400)
        return Reminders.notices(for: store.book, payments: settings.payments, debts: settings.debts, loans: settings.loans).contains { $0.date <= soon }
    }
}
