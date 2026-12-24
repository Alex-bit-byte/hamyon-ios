#if os(iOS)
import SwiftUI
import UIKit

/// The three buttons that fly out of the "+" while it is held: slide the finger to one and let go.
@MainActor @Observable
final class QuickMenu {
    static let shared = QuickMenu()

    private(set) var open = false
    private(set) var hovered: Int?
    /// The middle of the "+", in the window.
    private(set) var anchor = CGPoint.zero
    /// How wide the "+" is: the cross that covers it is the same circle.
    private(set) var size: CGFloat = 56
    /// The action picked and not yet carried out.
    var chosen: QuickAction?
    private var closedAt = Date.distantPast

    var justUsed: Bool { open || Date.now.timeIntervalSince(closedAt) < 0.6 }

    /// How far each button is from straight up, to the left, and how far from the "+".
    private static let angles: [Double] = [6, 41, 76]
    private static let radius: Double = 184

    func position(_ index: Int) -> CGPoint {
        let angle = Self.angles[index] * .pi / 180
        return CGPoint(x: anchor.x - Self.radius * sin(angle), y: anchor.y - Self.radius * cos(angle))
    }

    func begin(over plus: CGRect) {
        anchor = CGPoint(x: plus.midX, y: plus.midY)
        size = max(plus.width, plus.height)
        hovered = nil
        open = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func move(to point: CGPoint) {
        let near = (0..<QuickAction.slots).first { hypot(position($0).x - point.x, position($0).y - point.y) < 52 }
        if near != hovered {
            hovered = near
            if near != nil { UISelectionFeedbackGenerator().selectionChanged() }
        }
    }

    func end(cancelled: Bool) {
        guard open else { return }
        if !cancelled, let hovered { chosen = AppSettings.shared.shownQuickActions[hovered] }
        open = false
        hovered = nil
        closedAt = .now
    }
}

/// The "+" is an item of the system tab bar, which takes no gesture of its own; the window listens instead.
private struct HoldOnPlus: UIViewRepresentable {
    func makeUIView(context: Context) -> Listener { Listener() }
    func updateUIView(_ view: Listener, context: Context) {}

    final class Listener: UIView, UIGestureRecognizerDelegate {
        private var recognizer: UILongPressGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer = nil
            guard let window else { return }
            let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed))
            press.minimumPressDuration = 0.3
            press.delegate = self
            window.addGestureRecognizer(press)
            recognizer = press
        }

        @objc private func pressed(_ press: UILongPressGestureRecognizer) {
            guard let window = press.view as? UIWindow else { return }
            let point = press.location(in: window)
            switch press.state {
            case .began:
                guard let frame = plusFrame(in: window) else { return }
                // The bar must not take the same finger for dragging its own highlight.
                cancelGestures(under: window, except: press)
                QuickMenu.shared.begin(over: frame)
            case .changed: QuickMenu.shared.move(to: point)
            case .ended: QuickMenu.shared.end(cancelled: false)
            case .cancelled, .failed: QuickMenu.shared.end(cancelled: true)
            default: break
            }
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let window, window.rootViewController?.presentedViewController == nil,
                  let frame = plusFrame(in: window) else { return false }
            return frame.contains(touch.location(in: window))
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        /// The "+" is a round control of its own beside the tabs, small when the bar shrinks on scroll.
        /// Where it sits among the tabs instead, it is found by the words under it: the items carry no
        /// accessibility label unless VoiceOver is on.
        private func plusFrame(in window: UIWindow) -> CGRect? {
            var queue: [(view: UIView, shown: Bool, inBar: Bool)] = [(window, true, false)]
            var full: CGRect?
            while !queue.isEmpty {
                let (view, wasShown, wasInBar) = queue.removeFirst()
                let shown = wasShown && !view.isHidden && view.alpha > 0.01
                let inBar = wasInBar || view is UITabBar
                if shown, inBar, view is UIControl, view.bounds.width <= 70,
                   abs(view.bounds.width - view.bounds.height) <= 6 {
                    let frame = view.convert(view.bounds, to: window)
                    if frame.width >= 40, frame.midX > window.bounds.midX { return frame }
                }
                if shown, full == nil, (view as? UILabel)?.text == "Новая запись" {
                    // Up from the label to the whole item.
                    var item = view
                    while let parent = item.superview, parent.bounds.width <= 140, parent.bounds.height <= 70 { item = parent }
                    let frame = item.convert(item.bounds, to: window)
                    if frame.width >= 40, frame.midY > window.bounds.height - 130 { full = frame }
                }
                queue += view.subviews.map { ($0, shown, inBar) }
            }
            return full
        }

        private func cancelGestures(under view: UIView, except: UIGestureRecognizer) {
            for recognizer in view.gestureRecognizers ?? [] where recognizer !== except && recognizer.isEnabled {
                recognizer.isEnabled = false
                recognizer.isEnabled = true
            }
            view.subviews.forEach { cancelGestures(under: $0, except: except) }
        }
    }
}

private struct QuickAccessOverlay: View {
    private let menu = QuickMenu.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { _ in
            ZStack {
                if menu.open {
                    Color.black.opacity(0.62)
                    ForEach(Array(AppSettings.shared.shownQuickActions.enumerated()), id: \.element) { index, action in
                        QuickButton(action: action, highlighted: menu.hovered == index)
                            .position(menu.position(index))
                            .transition(reduceMotion ? .opacity : .offset(x: menu.anchor.x - menu.position(index).x,
                                                                           y: menu.anchor.y - menu.position(index).y)
                                .combined(with: .scale(scale: 0.3)).combined(with: .opacity))
                    }
                    // The same button, its "+" turned into a cross.
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .semibold))
                        .rotationEffect(.degrees(45))
                        .foregroundStyle(Palette.accent)
                        .frame(width: menu.size, height: menu.size)
                        .background(Color.cardBackground, in: Circle())
                        .position(menu.anchor)
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: menu.open)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// A coloured circle with its name above.
struct QuickButton: View {
    let action: QuickAction
    var highlighted = false

    var body: some View {
        Image(systemName: action.icon)
            .font(.app(size: 24, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 62, height: 62)
            .background(action.color, in: Circle())
            .overlay { Circle().strokeBorder(.white, lineWidth: highlighted ? 3 : 0) }
            .overlay(alignment: .top) {
                Text(action.title)
                    .font(.app(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .fixedSize()
                    .offset(y: -24)
            }
            .scaleEffect(highlighted ? 1.18 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: highlighted)
    }
}

/// Carries out the chosen action: a record, or a new debt, budget and so on within the free limits.
private struct QuickActionRunner: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(Store.self) private var store
    @State private var form: QuickAction?
    @State private var paywall: PlusFeature?

    func body(content: Content) -> some View {
        content
            .onChange(of: QuickMenu.shared.chosen) { _, action in
                guard let action else { return }
                QuickMenu.shared.chosen = nil
                run(action)
            }
            .entryPanel(item: $form, height: 760) { action in
                sheet(action).appAppearance()
            }
            .paywall($paywall)
    }

    private func run(_ action: QuickAction) {
        switch action {
        case .expense: router.newRecord(type: .expense, accountID: router.addAccountID)
        case .income: router.newRecord(type: .income, accountID: router.addAccountID)
        case .transfer: router.newRecord(type: .transfer, accountID: router.addAccountID)
        case .template: form = .template
        case .debt: add(.debts, action)
        case .budget: add(.budgets, action)
        case .planned: add(.payments, action)
        case .goal: add(.goals, action)
        case .loan: add(.loans, action)
        case .account: add(.accounts, action)
        }
    }

    private func add(_ feature: PlusFeature, _ action: QuickAction) {
        Entitlements.shared.attempt(feature, in: store.book, paywall: { paywall = $0 }) { form = action }
    }

    @ViewBuilder private func sheet(_ action: QuickAction) -> some View {
        switch action {
        case .debt: DebtScreen(debt: nil)
        case .budget: BudgetScreen(budget: nil)
        case .planned: PlannedScreen(payment: nil)
        case .goal: GoalScreen(goal: nil)
        case .loan: LoanScreen(loan: nil)
        case .account: AccountScreen(account: nil)
        case .template: TemplatePicker { template in
            form = nil
            // The list has to be gone before the record opens over the same place.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                router.newRecord(type: template.type, template: template)
            }
        }
        case .expense, .income, .transfer: EmptyView()
        }
    }
}

private struct TemplatePicker: View {
    let pick: (RecordTemplate) -> Void
    @Environment(Store.self) private var store
    private let close = SheetCloser()

    var body: some View {
        NavigationStack {
            List {
                if store.book.templates.isEmpty {
                    Text("Шаблонов пока нет. Создайте их в настройках, раздел «Шаблоны».").foregroundStyle(Palette.note)
                }
                ForEach(store.book.templates) { template in
                    Button(template.name) { pick(template) }.foregroundStyle(.primary)
                }
                .cardRows()
            }
            .appListStyle()
            .navigationTitle("Запись из шаблона")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { close() } } }
        }
    }
}

extension View {
    func quickAccess() -> some View {
        background { HoldOnPlus() }
            .overlay { QuickAccessOverlay() }
            .modifier(QuickActionRunner())
    }
}

/// Settings: what sits on each of the three buttons.
struct QuickAccessSettings: View {
    @Bindable private var settings = AppSettings.shared

    var body: some View {
        Form {
            ListSection {
                HStack(spacing: 22) {
                    ForEach(settings.quickActions) { QuickButton(action: $0) }
                }
                .padding(.top, 30)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity)
                .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            } footer: {
                Text("Зажмите «+» и проведите пальцем к нужной кнопке. Обычное нажатие по-прежнему открывает расход.")
            }
            .cardRows()
            ListSection("Кнопки") {
                ForEach(0..<QuickAction.slots, id: \.self) { index in
                    let current = settings.quickActions[index]
                    Menu {
                        ForEach(QuickAction.allCases) { action in
                            Button {
                                settings.quickActions = QuickAction.assign(settings.quickActions, at: index, action)
                            } label: {
                                Label(menuTitle(action),
                                      systemImage: action == current ? "checkmark" : action.icon)
                            }
                        }
                    } label: {
                        HStack {
                            PickerRow(title: "Кнопка \(index + 1)", value: current.longTitle, icon: current.icon,
                                      tint: current.color)
                            Image(systemName: "chevron.up.chevron.down").font(.app(.caption)).foregroundStyle(Palette.note)
                        }
                    }
                    .tint(Color.primary)
                }
                if settings.quickActions != QuickAction.recommended {
                    Button("Вернуть рекомендуемые") { settings.quickActions = QuickAction.recommended }
                }
            }
            .cardRows()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle("Быстрый доступ")
        .inlineTitle()
    }

    private func menuTitle(_ action: QuickAction) -> String {
        QuickAction.recommended.contains(action) ? "\(action.longTitle) · реком." : action.longTitle
    }
}

private extension QuickAction {
    var color: Color { Color(light: hex, dark: hex) }
}
#endif
