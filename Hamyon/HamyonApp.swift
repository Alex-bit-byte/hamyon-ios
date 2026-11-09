import SwiftUI

@main struct HamyonApp: App {
    @State private var store = HamyonApp.makeStore()
    @State private var router = Router()
    /// UI tests and demos start straight on the main screen.
    @State private var showingSplash = !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory")

    private static func makeStore() -> Store {
        #if DEBUG
        // UI tests run on data in memory, so they never touch the saved file.
        let store = ProcessInfo.processInfo.arguments.contains("-HamyonInMemory") ? Store(fileURL: nil) : Store()
        if DemoData.requested, !store.book.isSetUp { store.update { $0 = DemoData.book() } }
        #else
        let store = Store()
        #endif
        // Reminders follow the saved data only, never the in-memory data of UI tests.
        if !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory") {
            store.onChange = { old, new in Notifier.shared.bookChanged(before: old, after: new) }
        }
        return store
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if store.book.isSetUp {
                    RootView()
                } else {
                    OnboardingView()
                }
                if showingSplash {
                    SplashView(onReveal: {}, onFinish: { showingSplash = false })
                }
            }
            #if os(macOS)
            // The Mac window toolbar sits above the content, so hide it while the splash is shown.
            .toolbar(showingSplash ? .hidden : .automatic, for: .windowToolbar)
            #endif
            .environment(store)
            .environment(router)
            .preferredColorScheme(AppTheme.shared.appearance.scheme)
            .environment(\.locale, Locale(identifier: "ru_RU"))
            .tint(Palette.accent)
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 820)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Новая запись") { router.newRecord() }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(!store.book.isSetUp)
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

    /// A tap on a tab: switches to it, and a tap on Home (or on the tab already open) goes back to its first screen.
    func select(_ new: AppTab) {
        if new == tab || new == .home { resets[new, default: 0] += 1 }
        // Leaving a tab closes its panels and the record form.
        if new != tab { resets[tab, default: 0] += 1 }
        editor = nil
        tab = new
    }

    func newRecord(type: RecordType = .expense, accountID: UUID? = nil, template: RecordTemplate? = nil) {
        editor = RecordEditorRequest(existing: nil, type: type, accountID: accountID, template: template)
    }

    func edit(_ record: Record) {
        editor = RecordEditorRequest(existing: record, type: record.type, accountID: record.accountID, template: nil)
    }
}

struct RecordEditorRequest: Identifiable {
    let id = UUID()
    let existing: Record?
    let type: RecordType
    let accountID: UUID?
    let template: RecordTemplate?
}

enum AppTab: Hashable {
    case home, records, statistics, planning, more
}
