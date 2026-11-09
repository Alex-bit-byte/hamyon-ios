import SwiftUI

@main struct HamyonApp: App {
    @State private var store = HamyonApp.makeStore()
    @State private var router = Router()

    private static func makeStore() -> Store {
        #if DEBUG
        // UI tests run on data in memory, so they never touch the saved file.
        let store = ProcessInfo.processInfo.arguments.contains("-HamyonInMemory") ? Store(fileURL: nil) : Store()
        if DemoData.requested, !store.book.isSetUp { store.update { $0 = DemoData.book() } }
        #else
        let store = Store()
        #endif
        return store
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.book.isSetUp {
                    RootView()
                } else {
                    OnboardingView()
                }
            }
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
