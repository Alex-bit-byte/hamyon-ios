import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var day = Date.now.startOfDay

    /// On the iPhone Settings is reached from the gear on Home, not from the tab bar.
    private static var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    #if os(iOS)
    /// Keeps the "+" apart from the tabs: iOS 27 has a role for that, on iOS 26 the search role did it.
    private static var addRole: TabRole {
        if #available(iOS 27.0, *) { .prominent } else { .search }
    }

    private static var plusImage: UIImage {
        let plus = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(weight: .semibold))
        return plus?.withTintColor(UIColor(Palette.accent), renderingMode: .alwaysOriginal) ?? UIImage()
    }
    #endif

    var body: some View {
        @Bindable var router = router
        TabView(selection: Binding(get: { router.tab }, set: { new in
            // The "+" is a button that lives in the tab bar: it opens the form and leaves the tab as it was.
            if new == .add {
                #if os(iOS)
                // Letting go after holding the "+" is not a tap on it.
                if QuickMenu.shared.justUsed { return }
                #endif
                router.newRecord(accountID: router.addAccountID)
            } else { router.select(new) }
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
            Tab("Настройки", systemImage: "gear", value: AppTab.settings) {
                NavigationStack { SettingsView() }.id(router.resets[.settings, default: 0])
            }
            .hidden(Self.isPhone)
            #if os(iOS)
            Tab(value: AppTab.add, role: Self.addRole) {
                Color.clear
            } label: {
                // The bar draws its items white whatever the tint, so the "+" brings its own colour.
                Label { Text("Новая запись") } icon: { Image(uiImage: Self.plusImage) }
            }
            // The bar on top of the iPad has no room for it and hides it behind an arrow: there it is in the toolbar.
            .hidden(!Self.isPhone)
            #endif
        }
        .tint(Palette.accent)
        .guideTour()
        // Larger than the system default, like Finans.
        #if os(macOS)
        .font(.app(.title3))
        .controlSize(.large)
        #else
        .dynamicTypeSize(.large ... .xxLarge)
        // The guide points at the tabs, so the bar stays whole under it.
        .tabBarMinimizeBehavior(Guide.shared.step == nil ? .onScrollDown : .never)
        .quickAccess()
        #endif
        .entryPanel(item: $router.editor) { request in
            RecordForm(request: request)
                .appAppearance()
        }
        .asksForReview()
        .task {
            // Reminders whose time has come move into the notifications list.
            while !Task.isCancelled {
                NoticeInbox.shared.sync(store.ownBook)
                checkDay()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onAppear {
            store.runDuePayments()
            if !LaunchArguments.contains("-HamyonInMemory") {
                Notifier.shared.bookChanged(before: nil, after: store.ownBook)
                store.sweepPhotos()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkDay(); store.runDuePayments(); NoticeInbox.shared.sync(store.ownBook) }
        }
    }

    /// Records dated ahead enter the balance when their day comes, even if the app stayed open overnight.
    private func checkDay() {
        let today = Date.now.startOfDay
        guard today != day else { return }
        day = today
        store.dayChanged()
    }
}

/// The round "+" that opens a new record, placed in the toolbar of the main screens.
struct NewRecordButton: View {
    @Environment(Router.self) private var router
    var accountID: UUID?
    /// Nil is the colour of the theme.
    var ink: Color?

    var body: some View {
        Button { router.newRecord(accountID: accountID) } label: {
            Image(systemName: "plus")
        }
        .tint(ink ?? Palette.accent)
        .accessibilityLabel("Новая запись")
        #if os(macOS)
        .help(tr("Новая запись (⌘N)"))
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
    /// Swipe to the left to delete, in the lists of the plans. The list asks before it deletes.
    func deleteSwipe(_ ask: @escaping () -> Void) -> some View {
        swipeActions(edge: .trailing) {
            // Not a destructive role: the row must stay until the question is answered.
            Button(action: ask) { Label("Удалить", systemImage: "trash") }
                .tint(Palette.expense)
        }
    }

    /// The "+" for a new record: floating on the iPhone, in the toolbar on the Mac and iPad.
    func addRecordButton(accountID: UUID? = nil, ink: Color? = nil) -> some View {
        #if os(iOS)
        // On the iPhone the "+" sits beside the tab bar; a screen of one account tells it which account to use.
        modifier(AccountForAdd(id: accountID))
            .toolbar {
                if !ScreenTurn.isPhone {
                    ToolbarItem(placement: .topBarTrailing) { NewRecordButton(accountID: accountID, ink: ink) }
                }
            }
        #else
        toolbar {
            ToolbarItem(placement: .primaryAction) { NewRecordButton(accountID: accountID) }
        }
        #endif
    }

    /// The title of a tab's first screen: large, on the left, on the same row as its buttons (as on Android).
    /// `ownCenter`: the screen puts something of its own in the middle of the header.
    func screenTitle(_ title: String, ownCenter: Bool = false) -> some View {
        #if os(iOS)
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            // Scrolled content ends at the lower edge of the header instead of showing through the title.
            .scrollEdgeEffectStyle(.hard, for: .top)
            .toolbar {
                if !ownCenter {
                    ToolbarItem(placement: .principal) { Color.clear.frame(width: 0, height: 0).accessibilityHidden(true) }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Text(title).font(.app(size: 26, weight: .heavy)).fixedSize().accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        #else
        navigationTitle(title)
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
