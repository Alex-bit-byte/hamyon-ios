import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var router = router
        TabView(selection: Binding(get: { router.tab }, set: { router.select($0) })) {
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
            Tab("Ещё", systemImage: "ellipsis.circle", value: AppTab.more) {
                NavigationStack { MoreView() }.id(router.resets[.more, default: 0])
            }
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

/// The big floating "+" at the bottom of the home and records screens on the iPhone.
struct FloatingAddButton: View {
    @Environment(Router.self) private var router
    var accountID: UUID?

    var body: some View {
        Button { router.newRecord(accountID: accountID) } label: {
            Image(systemName: "plus")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .glassEffect(.regular.tint(Palette.accentStrong).interactive(), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Новая запись")
        .padding(.trailing, 20)
        .padding(.bottom, 12)
    }
}

extension View {
    /// The "+" for a new record: floating on the iPhone, in the toolbar on the Mac and iPad.
    func addRecordButton(accountID: UUID? = nil) -> some View {
        #if os(iOS)
        overlay(alignment: .bottomTrailing) {
            if UIDevice.current.userInterfaceIdiom == .phone { FloatingAddButton(accountID: accountID) }
        }
        .toolbar {
            if UIDevice.current.userInterfaceIdiom != .phone {
                ToolbarItem(placement: .primaryAction) { NewRecordButton(accountID: accountID) }
            }
        }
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
