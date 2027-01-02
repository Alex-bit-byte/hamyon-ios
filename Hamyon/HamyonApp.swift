import SwiftUI
#if os(macOS)
import AppKit
#endif

@main struct HamyonApp: App {
    init() { AppFont.register() }

    @State private var store = HamyonApp.makeStore()
    @State private var router = Router()
    @State private var lock = AppLock.shared
    @Environment(\.scenePhase) private var scenePhase
    /// UI tests and demos start straight on the main screen.
    @AppStorage("introSeen") private var introSeen = false
    @State private var introFinished = false
    /// The arrow on the currency page leads back to the welcome page it was reached from.
    @State private var replayingIntro = false
    @State private var introPage = IntroView.lastPage
    @State private var showingNews = false
    @State private var showingSplash = !LaunchArguments.contains("-HamyonInMemory")
        || LaunchArguments.contains("-HamyonSplash")

    private static func makeStore() -> Store {
        #if DEBUG
        // UI tests run on data in memory, so they never touch the saved file.
        let store = LaunchArguments.contains("-HamyonInMemory") ? Store(fileURL: nil) : Store()
        if DemoData.requested, !store.book.isSetUp { store.update { $0 = LaunchArguments.contains("-HamyonBig") ? DemoData.bigBook() : DemoData.book() } }
        #else
        let store = Store()
        #endif
        // Reminders follow the saved data only, never the in-memory data of UI tests.
        if !LaunchArguments.contains("-HamyonInMemory") {
            store.onChange = { old, new in Notifier.shared.bookChanged(before: old, after: new) }
        }
        // The file is written in the background: quitting waits for it.
        #if os(macOS)
        let quitting = NSApplication.willTerminateNotification
        #else
        let quitting = UIApplication.willTerminateNotification
        #endif
        NotificationCenter.default.addObserver(forName: quitting, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { _ = store.flush() }
        }
        // A demo or a test is nobody's choice of a language.
        if !LaunchArguments.contains("-HamyonInMemory") { Language.shared.keepRussianForOldUsers(isSetUp: store.book.isSetUp) }
        // Not when the file could not be read: that is an old user, whose reminders must not be lost.
        if !LaunchArguments.contains("-HamyonInMemory"), store.blockedReason == nil, store.loadProblem == nil {
            ReminderSettings.shared.settle(isSetUp: store.book.isSetUp)
            AppUpdate.shared.settle(isSetUp: store.book.isSetUp)
        }
        startSync(store)
        return store
    }

    private static func startSync(_ store: Store) {
        #if DEBUG
        // Tests never reach a cloud.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        let inMemory = LaunchArguments.contains("-HamyonInMemory")
        if let path = UserDefaults.standard.string(forKey: "HamyonCloudFolder") {
            let folder = URL(fileURLWithPath: path)
            CloudSync.shared.start(store, drives: [.icloud: FolderDrive(folder: folder),
                                                   .google: FolderDrive(folder: folder.appendingPathComponent("google"), owner: CloudPerson(name: tr("Проба Пробова"), email: "proba@gmail.com"))],
                                   folder: inMemory ? nil : Store.syncFolder, defaults: inMemory ? nil : .standard)
            return
        }
        // Demos never reach the real cloud.
        if inMemory { return }
        #endif
        var drives: [Cloud: any CloudDrive] = [:]
        drives[.icloud] = ICloudDrive()
        drives[.google] = GoogleDrive()
        CloudSync.shared.start(store, drives: drives, folder: Store.syncFolder)
    }

    /// Asks the system for the time to send the last changes after the app is left.
    private func sendLastChanges() {
        #if os(iOS)
        var ticket = UIBackgroundTaskIdentifier.invalid
        func finish() {
            guard ticket != .invalid else { return }
            UIApplication.shared.endBackgroundTask(ticket)
            ticket = .invalid
        }
        ticket = UIApplication.shared.beginBackgroundTask { finish() }
        Task { await CloudSync.shared.hurry(); finish() }
        #else
        Task { await CloudSync.shared.hurry() }
        #endif
    }

    /// Hands the current numbers to the widgets (also when the lock or the hidden amounts changed meanwhile).
    private func publishWidgets() {
        #if DEBUG
        if LaunchArguments.contains("-HamyonInMemory"), !DemoData.requested { return }
        #endif
        guard store.blockedReason == nil else { return }
        WidgetFeed.publish(store.ownBook)
    }

    /// The welcome pages come once, before the first-run screen; tests skip them (`-HamyonIntro` forces them).
    private var showIntro: Bool {
        if replayingIntro { return true }
        if LaunchArguments.contains("-HamyonIntro") { return !introFinished }
        #if DEBUG
        // The demo book is set up from the start, so this is after «Стереть всё»: begin anew, as the real app does.
        if DemoData.requested { return !introFinished }
        #endif
        return !introSeen && !LaunchArguments.contains("-HamyonInMemory")
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if let reason = store.blockedReason {
                    // The saved file is left untouched; there is nothing safe to show or edit.
                    ZStack {
                        AppBackground()
                        ContentUnavailableView("Данные не открыты", systemImage: "exclamationmark.lock", description: Text(reason))
                    }
                } else if store.book.isSetUp, !ReminderSettings.shared.offered {
                    ReminderOfferView()
                } else if store.book.isSetUp {
                    RootView()
                } else if showIntro {
                    IntroView(start: replayingIntro ? introPage : nil) { page in
                        introPage = page
                        introSeen = true
                        withAnimation(.easeInOut(duration: 0.3)) { introFinished = true; replayingIntro = false }
                    }
                } else {
                    OnboardingView { withAnimation(.easeInOut(duration: 0.3)) { replayingIntro = true } }
                }
                if lock.locked { LockScreen(lock: lock) }
                if showingSplash {
                    SplashView(onReveal: {}, onFinish: { showingSplash = false })
                }
            }
            #if os(macOS)
            // The Mac window toolbar sits above the content, so hide it while the splash or the lock is shown.
            .toolbar(showingSplash || lock.locked ? .hidden : .automatic, for: .windowToolbar)
            #endif
            .onChange(of: store.book.isSetUp) { _, done in if done { introFinished = false } }
            .onChange(of: scenePhase) { _, phase in
                // Already when the app stops being in front: by the time it is in the background
                // the system has taken its picture for the app switcher.
                if phase != .active { lock.lockIfNeeded(); store.flush(); publishWidgets(); sendLastChanges() }
                if phase == .active {
                    Task { await lock.returned() }
                    Task { await PlusShop.shared.recheck() }
                    Task { await AppUpdate.shared.check() }
                }
            }
            .task { lock.showCover(); await lock.unlock() }
            .task { PlusShop.shared.start() }
            .task { await AppUpdate.shared.check() }
            // Only over the main screen, once nothing covers it.
            .onChange(of: showingSplash || lock.locked || lock.veiled || !store.book.isSetUp, initial: true) { _, covered in
                if !covered, router.editor == nil, !AppUpdate.shared.news.isEmpty { showingNews = true }
            }
            .sheet(isPresented: $showingNews, onDismiss: { AppUpdate.shared.newsShown() }) {
                WhatsNewView(items: AppUpdate.shared.news).appAppearance()
            }
            .task(id: scenePhase) { if scenePhase == .active { await CloudSync.shared.watch() } }
            // Shown over the first-run screen too: a file that was set aside leaves the app empty.
            .alert(tr("Данные"), isPresented: Binding(get: { store.loadProblem != nil }, set: { if !$0 { store.loadProblem = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: {
                Text(store.loadProblem ?? "")
            }
            .alert(tr("Вход"), isPresented: Binding(get: { lock.notice != nil }, set: { if !$0 { lock.notice = nil } })) {
                Button(tr("Понятно"), role: .cancel) {}
            } message: {
                Text(lock.notice ?? "")
            }
            .onOpenURL { router.handle($0) }
            .task {
                // Not while the first screen is being drawn.
                try? await Task.sleep(for: .seconds(3))
                publishWidgets()
            }
            .task {
                guard !LaunchArguments.contains("-HamyonInMemory") else { return }
                Notifier.shared.onOpen = { router.openNotifications() }
                Notifier.shared.listen()
            }
            .environment(store)
            .environment(router)
            .preferredColorScheme(AppTheme.shared.shownAppearance.scheme)
            .environment(\.locale, Language.shared.locale)
            // Text without a font of its own takes the app's face too.
            .environment(\.font, .app(.body))
            .tint(Palette.accent)
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 820)
        .commands {
            CommandGroup(after: .newItem) {
                Button(tr("Новая запись")) { router.newRecord() }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(!store.book.isSetUp || lock.locked)
            }
        }
        #endif
    }
}

/// What is open across tabs: the record form and the selected tab.
@Observable
final class Router {
    var tab = AppTab.home
    var editor: RecordEditorRequest?
    /// Bumped to rebuild a tab's navigation stack, which brings it back to its first screen.
    private(set) var resets: [AppTab: Int] = [:]
    /// What is open inside the Planning tab, so a notification can open a loan or a debt directly.
    var planningPath = NavigationPath()
    /// What is open inside the Home tab.
    var homePath = NavigationPath()
    /// The Statistics page to show when the tab opens, set by a tap on a Home widget.
    var statisticsPage: StatisticsPage?
    /// The account whose screen is open, so the "+" beside the tab bar adds to it.
    var addAccountID: UUID?

    /// A tap on a tab: switches to it, and a tap on Home (or on the tab already open) goes back to its first screen.
    func select(_ new: AppTab) {
        if new == tab || new == .home { resets[new, default: 0] += 1 }
        // Leaving a tab closes its panels and the record form.
        if new != tab { resets[tab, default: 0] += 1 }
        // A rebuilt stack starts from its first screen, so the pushed screens go too.
        if new == tab || new == .home || tab == .home { homePath = NavigationPath() }
        if new == tab || tab == .planning { planningPath = NavigationPath() }
        editor = nil
        tab = new
    }

    /// A tap on a widget: hamyon://record?type=expense, hamyon://screen/planned, hamyon://quick/debt.
    func handle(_ url: URL) {
        guard url.scheme == "hamyon" else { return }
        let target = url.host ?? ""
        let path = url.pathComponents.dropFirst().first ?? ""
        switch target {
        case "record":
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let type = items.first { $0.name == "type" }?.value
            // The widget calculator hands over what it counted.
            let amount = items.first { $0.name == "amount" }?.value.flatMap { Money.parse($0) }.flatMap { $0 > 0 ? $0 : nil }
            newRecord(type: RecordType(rawValue: type ?? "") ?? .expense, amount: amount)
        case "screen":
            switch path {
            case "planned": open(section: .planned)
            case "budgets": open(section: .budgets)
            case "records": select(.records)
            case "statistics": select(.statistics)
            default: break
            }
        case "quick":
            #if os(iOS)
            if let action = QuickAction(rawValue: path) { QuickMenu.shared.chosen = action }
            #endif
        default: break
        }
    }

    /// Opens the screen a notification points at.
    func open(_ target: NoticeTarget) {
        var path = NavigationPath()
        switch target {
        case .payment(let id): path.append(PlanningSection.planned); path.append(PaymentRef(id: id))
        case .loan(let id): path.append(PlanningSection.loans); path.append(LoanRef(id: id))
        case .debt(let id): path.append(PlanningSection.debts); path.append(DebtRef(id: id))
        case .budget(let id): path.append(PlanningSection.budgets); path.append(id)
        }
        select(.planning)
        planningPath = path
    }

    /// Back to a clean Home, for example after all data was erased.
    func resetToHome() {
        planningPath = NavigationPath()
        homePath = NavigationPath()
        editor = nil
        for tab in [AppTab.home, .records, .statistics, .planning, .settings] { resets[tab, default: 0] += 1 }
        tab = .home
    }

    /// Opens the notifications list (a tap on a delivered notification).
    func openNotifications() {
        var path = NavigationPath()
        path.append(NotificationsRoute())
        select(.home)
        homePath = path
    }

    /// Opens Statistics on the given page.
    func openStatistics(_ page: StatisticsPage) {
        statisticsPage = page
        tab = .statistics
    }

    /// Opens one of the sections of the Planning tab.
    func open(section: PlanningSection) {
        var path = NavigationPath()
        path.append(section)
        select(.planning)
        planningPath = path
    }

    func newRecord(type: RecordType = .expense, accountID: UUID? = nil, template: RecordTemplate? = nil,
                   amount: Minor? = nil, shoppingID: UUID? = nil) {
        editor = RecordEditorRequest(existing: nil, type: type, accountID: accountID, template: template, amount: amount, shoppingID: shoppingID)
    }

    /// The expense of a shopping list is recorded: back from the list to the lists.
    func finishShopping() {
        if !planningPath.isEmpty { planningPath.removeLast() }
    }

    func edit(_ record: Record) {
        editor = RecordEditorRequest(existing: record, type: record.type, accountID: record.accountID, template: nil)
    }

    /// A tap on a record: a record that belongs to a debt, a loan, a goal or a planned payment opens that
    /// (the record itself can be changed from there); any other record opens its own form.
    func open(_ record: Record, in book: Book) {
        if let id = record.debtID, book.debts.contains(where: { $0.id == id }) {
            open(.debt(id))
        } else if let id = record.loanID, book.loan(id) != nil {
            open(.loan(id))
        } else if let id = record.goalID, book.goals.contains(where: { $0.id == id }) {
            open(section: .goals)
            planningPath.append(GoalRef(id: id))
        } else if let id = record.plannedPaymentID, book.planned.contains(where: { $0.id == id }) {
            open(section: .planned)
            planningPath.append(PlannedRef(id: id))
        } else {
            edit(record)
        }
    }
}

struct NotificationsRoute: Hashable {}

struct RecordEditorRequest: Identifiable {
    let id = UUID()
    let existing: Record?
    let type: RecordType
    let accountID: UUID?
    let template: RecordTemplate?
    /// An amount typed beforehand (the basket of a shopping list).
    var amount: Minor?
    /// The shopping list the expense comes from: what was bought leaves it once the record is saved.
    var shoppingID: UUID?
}

enum AppTab: Hashable {
    case home, records, statistics, planning, settings
    /// Not a screen: the round "+" beside the tab bar on iOS, which opens a new record.
    case add
}

#if os(iOS)
import UIKit

/// The lock screen in a window above everything the app shows, one for each window the app has on the iPad. A cover inside the main window
/// would sit under an open sheet, which stayed visible and usable while Face ID was asking.
@MainActor
enum LockCover {
    private static var covers: [ObjectIdentifier: UIWindow] = [:]

    static func set(_ shown: Bool, lock: AppLock) {
        guard shown else {
            // Fades away, so a quick return does not blink.
            let old = Array(covers.values)
            covers = [:]
            UIView.animate(withDuration: 0.18, animations: { old.forEach { $0.alpha = 0 } }) { _ in old.forEach { $0.isHidden = true } }
            return
        }
        let bare = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.filter { covers[ObjectIdentifier($0)] == nil }
        guard !bare.isEmpty else { return }
        // Put the system keyboard away: it lives above the app's windows.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        for scene in bare { covers[ObjectIdentifier(scene)] = cover(scene, lock: lock) }
    }

    private static func cover(_ scene: UIWindowScene, lock: AppLock) -> UIWindow {
        let cover = UIWindow(windowScene: scene)
        cover.windowLevel = .alert + 1
        cover.rootViewController = UIHostingController(rootView: LockScreen(lock: lock).appAppearance().tint(Palette.accent))
        switch AppTheme.shared.shownAppearance.scheme {
        case .dark: cover.overrideUserInterfaceStyle = .dark
        case .light: cover.overrideUserInterfaceStyle = .light
        default: cover.overrideUserInterfaceStyle = .unspecified
        }
        cover.isHidden = false
        return cover
    }
}
#endif

/// Covers the app until the device says it is the owner.
struct LockScreen: View {
    let lock: AppLock

    var body: some View {
        ZStack {
            AppBackground()
            // While the app is only veiled (just left, or just back) the cover is plain: no lock, no button.
            if lock.locked {
                VStack(spacing: 18) {
                    Image(systemName: "lock.fill").font(.app(size: 44)).foregroundStyle(Palette.accent)
                    Text("Hamyon закрыт").font(.app(.title2).weight(.semibold))
                    Button("Открыть") { Task { await lock.unlock() } }
                        .buttonStyle(.borderedProminent)
                        .tint(Palette.accent)
                        .controlSize(.large)
                }
            }
        }
        .ignoresSafeArea()
    }
}
