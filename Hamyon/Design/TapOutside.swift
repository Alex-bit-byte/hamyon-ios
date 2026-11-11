import SwiftUI

#if os(iOS)
import UIKit

/// A tap anywhere that is not a text field, the amount field or the keypad puts the keyboard and the keypad away.
/// It listens on the whole window without taking the touch from whatever was tapped.
struct TapOutsideDismisser: UIViewRepresentable {
    /// The keypad to hide too, when the form has one.
    var keypadShown: Binding<Bool>?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.keypadShown = keypadShown
        // The view has no window until it is on screen.
        DispatchQueue.main.async { context.coordinator.attach(to: view.window) }
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.detach() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var keypadShown: Binding<Bool>?
        private weak var window: UIWindow?
        private var recognizer: UITapGestureRecognizer?

        func attach(to window: UIWindow?) {
            guard let window, self.window !== window else { return }
            detach()
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            tap.cancelsTouchesInView = false
            tap.delaysTouchesEnded = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            self.window = window
            recognizer = tap
        }

        func detach() {
            if let recognizer { window?.removeGestureRecognizer(recognizer) }
            recognizer = nil
            window = nil
        }

        @objc private func tapped() {
            // After the tapped control has handled its own touch, or the layout change swallows it.
            DispatchQueue.main.async { [weak self] in
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                self?.keypadShown?.wrappedValue = false
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Typing fields keep their taps.
            var view = touch.view
            while let current = view {
                if current is UITextField || current is UITextView { return false }
                view = current.superview
            }
            // So do the amount field and the keypad.
            guard let window else { return true }
            let point = touch.location(in: window)
            for zone in InputZoneView.live.allObjects where zone.window === window {
                if zone.convert(zone.bounds, to: window).contains(point) { return false }
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// Marks the area of the amount field and the keypad, where a tap must not send them away.
final class InputZoneView: UIView {
    static let live = NSHashTable<InputZoneView>.weakObjects()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        InputZoneView.live.add(self)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

struct InputZone: UIViewRepresentable {
    func makeUIView(context: Context) -> InputZoneView { InputZoneView() }
    func updateUIView(_ view: InputZoneView, context: Context) {}
}
#endif

extension View {
    /// The keyboard (and the keypad, if given) goes away on a tap outside the typing fields. iPhone only.
    @ViewBuilder func dismissInputOnTapOutside(keypadShown: Binding<Bool>? = nil) -> some View {
        #if os(iOS)
        background(TapOutsideDismisser(keypadShown: keypadShown))
        #else
        self
        #endif
    }

    /// Where a tap must not dismiss the input: the amount field and the keypad.
    @ViewBuilder func inputZone() -> some View {
        #if os(iOS)
        background(InputZone())
        #else
        self
        #endif
    }
}
