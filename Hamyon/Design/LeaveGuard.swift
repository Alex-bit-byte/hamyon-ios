import SwiftUI

extension View {
    /// Keeps what was typed in a form: while it is `dirty`, a swipe down does not close the sheet but asks,
    /// and so does Escape on the Mac. The form's own cancel button sets `asking` itself when the form is dirty.
    func leaveGuard(dirty: Bool, asking: Binding<Bool>, message: String = tr("Введённое пропадёт."),
                    leave: @escaping () -> Void) -> some View {
        modifier(LeaveGuard(dirty: dirty, asking: asking, message: message, leave: leave))
    }
}

/// The question before leaving, for a form with a draft: remembers what the form held when it opened.
/// `entry` is all that can be typed or chosen in the form; amounts go in as numbers, so "5" and "5,00" are the same.
struct LeaveQuestion {
    var asking = false
    private var opened: [AnyHashable]?

    /// Call once the form is filled in from what is being edited.
    mutating func open(with entry: [AnyHashable]) {
        if opened == nil { opened = entry }
    }

    func isDirty(_ entry: [AnyHashable]) -> Bool {
        opened.map { $0 != entry } ?? false
    }

    /// The cancel button: asks first when something would be lost.
    mutating func cancel(_ entry: [AnyHashable], leave: () -> Void) {
        if isDirty(entry) { asking = true } else { leave() }
    }
}

extension View {
    func leaveGuard(_ question: Binding<LeaveQuestion>, entry: [AnyHashable], isNew: Bool, leave: @escaping () -> Void) -> some View {
        leaveGuard(dirty: question.wrappedValue.isDirty(entry), asking: question.asking,
                   message: isNew ? tr("Введённое пропадёт.") : tr("Изменения не сохранятся."), leave: leave)
    }
}

private struct LeaveGuard: ViewModifier {
    let dirty: Bool
    @Binding var asking: Bool
    let message: String
    let leave: () -> Void

    func body(content: Content) -> some View {
        guarded(content)
            .appDialog(isPresented: $asking, title: tr("Выйти без сохранения?"), message: message,
                       choices: [DialogChoice(title: tr("Выйти"), icon: "xmark", action: leave)])
    }

    @ViewBuilder private func guarded(_ content: Content) -> some View {
        #if os(iOS)
        content
            .interactiveDismissDisabled(dirty)
            .background { SwipeAttempt { asking = true }.accessibilityHidden(true) }
        #else
        content.onExitCommand { if dirty { asking = true } else { leave() } }
        #endif
    }
}

#if os(iOS)
/// Tells when the user tries to swipe away a sheet that does not let itself be swiped. SwiftUI only holds
/// such a sheet and says nothing, so the delegate of the presentation is listened to; everything else goes on to SwiftUI's own.
private struct SwipeAttempt: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> Anchor { Anchor() }

    func updateUIViewController(_ anchor: Anchor, context: Context) {
        anchor.listener.action = action
        anchor.install()
    }

    final class Anchor: UIViewController {
        let listener = Listener()

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            var root: UIViewController = self
            while let parent = root.parent { root = parent }
            guard root !== self, root.presentingViewController != nil,
                  let presentation = root.presentationController, presentation.delegate !== listener else { return }
            listener.original = presentation.delegate
            presentation.delegate = listener
        }
    }

    final class Listener: NSObject, UISheetPresentationControllerDelegate {
        var action: () -> Void = {}
        /// Read by the forwarding below, which UIKit calls on the main thread only.
        nonisolated(unsafe) weak var original: (any UIAdaptivePresentationControllerDelegate)?

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            original?.presentationControllerDidAttemptToDismiss?(presentationController)
            action()
        }

        nonisolated override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || original?.responds(to: selector) == true
        }

        nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
            original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector)
        }
    }
}
#endif
