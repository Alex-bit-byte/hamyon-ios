import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    /// On the iPhone Settings is reached from the gear on Home, not from the tab bar.
    private static var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    var body: some View {
        @Bindable var router = router
        TabView(selection: Binding(get: { router.tab }, set: { new in
            // The "+" is a button that lives in the tab bar: it opens the form and leaves the tab as it was.
            if new == .add { router.newRecord(accountID: router.addAccountID) } else { router.select(new) }
        })) {
            Tab("Главная", systemImage: "house", value: AppTab.home) {
                NavigationStack(path: $router.homePath) { DashboardView() }.id(router.resets[.home, default: 0])
            }
            Tab("Записи", systemImage: "list.bullet.rectangle", value: AppTab.records) {
                NavigationStack { RecordsView() }.id(router.resets[.records, default: 0])
            }
            Tab("Статистика", systemImage: "chart.pie", value: AppTab.statistics) {
                NavigationStack { StatisticsView() }.id(router.resets[.statistics, default: 0])
            }
            Tab("Планы", systemImage: "calendar", value: AppTab.planning) {
                NavigationStack(path: $router.planningPath) { PlanningView() }.id(router.resets[.planning, default: 0])
            }
            Tab("Настройки", systemImage: "gearshape", value: AppTab.settings) {
                NavigationStack { SettingsView() }.id(router.resets[.settings, default: 0])
            }
            .hidden(Self.isPhone)
            #if os(iOS)
            Tab(value: AppTab.add, role: .search) {
                Color.clear
            } label: {
                Label("Новая запись", systemImage: "plus")
            }
            #endif
        }
        .tint(Palette.accent)
        // Larger than the system default, like Finans.
        #if os(macOS)
        .font(.title3)
        .controlSize(.large)
        #else
        .dynamicTypeSize(.large ... .xxLarge)
        .tabBarMinimizeBehavior(.onScrollDown)
        #endif
        .entryPanel(item: $router.editor) { request in
            RecordForm(request: request)
                .appAppearance()
        }
        .task {
            // Reminders whose time has come move into the notifications list.
            while !Task.isCancelled {
                NoticeInbox.shared.sync(store.book)
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onAppear {
            store.runDuePayments()
            if !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory") {
                Notifier.shared.bookChanged(before: nil, after: store.book)
                store.sweepPhotos()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.runDuePayments(); NoticeInbox.shared.sync(store.book) }
        }
        .alert("Данные", isPresented: Binding(get: { store.loadProblem != nil }, set: { if !$0 { store.loadProblem = nil } })) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(store.loadProblem ?? "")
        }
    }
}

/// The round "+" that opens a new record, placed in the toolbar of the main screens.
struct NewRecordButton: View {
    @Environment(Router.self) private var router
    var accountID: UUID?

    var body: some View {
        Button { router.newRecord(accountID: accountID) } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel("Новая запись")
        #if os(macOS)
        .help("Новая запись (⌘N)")
        #endif
    }
}


/// Remembers which account's screen is open for the "+" in the tab bar.
struct AccountForAdd: ViewModifier {
    @Environment(Router.self) private var router
    let id: UUID?

    func body(content: Content) -> some View {
        content
            .onAppear { router.addAccountID = id }
            .onDisappear { if router.addAccountID == id { router.addAccountID = nil } }
    }
}

extension View {
    /// The "+" for a new record: floating on the iPhone, in the toolbar on the Mac and iPad.
    func addRecordButton(accountID: UUID? = nil) -> some View {
        #if os(iOS)
        // On iOS the "+" sits beside the tab bar; a screen of one account tells it which account to use.
        modifier(AccountForAdd(id: accountID))

        #else
        toolbar {
            ToolbarItem(placement: .primaryAction) { NewRecordButton(accountID: accountID) }
        }
        #endif
    }

    /// Inline titles on the iPhone, so screens match the compact look of Finans.
    func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
