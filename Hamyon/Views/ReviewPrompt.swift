import StoreKit
import SwiftUI

/// Brings up Apple's window with the stars after a new record. A window of our own, or a question before this one,
/// is against the rules of the App Store (5.6.1).
private struct ReviewPrompt: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    /// How many records there were when the form for a new one opened.
    @State private var before: Int?

    func body(content: Content) -> some View {
        content.onChange(of: router.editor?.id) {
            if let editor = router.editor {
                before = editor.existing == nil ? store.book.records.count : nil
            } else if let count = before {
                before = nil
                guard !store.showsDemo, store.book.records.count > count else { return }
                ReviewMoment.shared.recorded()
                if ReviewMoment.shared.isDue() { Task { await ask() } }
            }
        }
    }

    private func ask() async {
        // The form goes away first. If something else has come up meanwhile, the next record will do.
        try? await Task.sleep(for: .seconds(1.2))
        guard router.editor == nil, scenePhase == .active, !AppLock.shared.locked, Guide.shared.step == nil,
              AppUpdate.shared.news.isEmpty else { return }
        ReviewMoment.shared.asked()
        requestReview()
    }
}

extension View {
    func asksForReview() -> some View { modifier(ReviewPrompt()) }
}
