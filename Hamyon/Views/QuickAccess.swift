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
    /// The guide lets the user try the gesture: the buttons come up, nothing is opened.
    @ObservationIgnored var practice = false
    private var closedAt = Date.distantPast

    var justUsed: Bool { open || Date.now.timeIntervalSince(closedAt) < 0.6 }

    /// How far each button is from straight up, to the left, and how far from the "+".
    private static let angles: [Double] = [6, 41, 76]
    private static let radius: Double = 184

    func position(_ index: Int) -> CGPoint { Self.position(index, around: anchor) }

    /// The example in the settings stands by the same rule.
    static func position(_ index: Int, around plus: CGPoint) -> CGPoint {
        let angle = angles[index] * .pi / 180
        return CGPoint(x: plus.x - radius * sin(angle), y: plus.y - radius * cos(angle))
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
        if !cancelled, !practice, let hovered { chosen = AppSettings.shared.quickActions[hovered] }
        open = false
        hovered = nil
        closedAt = .now
    }
}

/// Where the items of the system tab bar are: it does not tell, so its views are searched.
@MainActor
enum TabBarItems {
    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }

    /// A sheet is open over the main screen.
    static var covered: Bool { keyWindow?.rootViewController?.presentedViewController != nil }

    static func plus() -> CGRect? { keyWindow.flatMap { plus(in: $0) } }

    /// The "+" is a round control of its own beside the tabs, small when the bar shrinks on scroll.
    /// Where it sits among the tabs instead, it is found by the words under it: the items carry no
    /// accessibility label unless VoiceOver is on.
    static func plus(in window: UIWindow) -> CGRect? {
        search(window, title: tr("Новая запись"), round: true)
    }

    /// A tab by the words under it. Nil when the bar is not at the bottom, as on the iPad.
    static func item(_ title: String) -> CGRect? { keyWindow.flatMap { search($0, title: title, round: false) } }

    /// The first of the buttons on the right of the header, found by its icon.
    static func headerButton() -> CGRect? {
        guard let window = keyWindow else { return nil }
        var queue: [(view: UIView, inBar: Bool)] = [(window, false)]
        var found: [CGRect] = []
        while !queue.isEmpty {
            let (view, wasInBar) = queue.removeFirst()
            guard !view.isHidden, view.alpha > 0.01 else { continue }
            let inBar = wasInBar || view is UINavigationBar
            if inBar, let icon = view as? UIImageView, icon.image != nil {
                let frame = view.convert(view.bounds, to: window)
                if (12...40).contains(frame.width), (12...40).contains(frame.height),
                   frame.midX > window.bounds.width * 0.6, frame.midX < window.bounds.width, frame.midY > 0 { found.append(frame) }
            }
            queue += view.subviews.map { ($0, inBar) }
        }
        return found.min { $0.midX < $1.midX }
    }

    private static func search(_ window: UIWindow, title: String, round: Bool) -> CGRect? {
        var queue: [(view: UIView, shown: Bool, inBar: Bool)] = [(window, true, false)]
        var full: CGRect?
        while !queue.isEmpty {
            let (view, wasShown, wasInBar) = queue.removeFirst()
            let shown = wasShown && !view.isHidden && view.alpha > 0.01
            let inBar = wasInBar || view is UITabBar
            if round, shown, inBar, view is UIControl, view.bounds.width <= 70,
               abs(view.bounds.width - view.bounds.height) <= 6 {
                let frame = view.convert(view.bounds, to: window)
                if frame.width >= 40, frame.midX > window.bounds.midX { return frame }
            }
            if shown, full == nil, (view as? UILabel)?.text == title {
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
                guard let frame = TabBarItems.plus(in: window) else { return }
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
                  let frame = TabBarItems.plus(in: window) else { return false }
            return frame.contains(touch.location(in: window))
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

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
                    ForEach(Array(AppSettings.shared.quickActions.enumerated()), id: \.element) { index, action in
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
    /// Which button it is, for the example in the settings.
    var number: Int?

    var body: some View {
        Image(systemName: action.icon)
            .font(.app(size: 24, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 62, height: 62)
            .background(action.color, in: Circle())
            .overlay { Circle().strokeBorder(.white, lineWidth: highlighted ? 3 : 0) }
            .overlay(alignment: .topTrailing) {
                if let number {
                    Text("\(number)")
                        .font(.app(size: 12, weight: .bold))
                        .foregroundStyle(action.color)
                        .frame(width: 20, height: 20)
                        .background(.white, in: Circle())
                }
            }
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
            .navigationTitle(tr("Запись из шаблона"))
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

/// Settings: the open menu as it really looks, a tap on one of its three buttons changes it.
struct QuickAccessSettings: View {
    @Bindable private var settings = AppSettings.shared
    @State private var editing: QuickSlot?

    var body: some View {
        Form {
            ListSection {
                QuickDemo { editing = QuickSlot(id: $0) }
                    .listRowInsets(EdgeInsets())
            } footer: {
                Text("Нажмите на кнопку в примере, чтобы сменить её действие.\n\nЗажмите «+» и проведите пальцем к нужной кнопке. Обычное нажатие по-прежнему открывает расход.")
            }
            .cardRows()
            if settings.quickActions != QuickAction.recommended {
                ListSection {
                    Button("Вернуть рекомендуемые") { settings.quickActions = QuickAction.recommended }
                }
                .cardRows()
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(tr("Быстрый доступ"))
        .inlineTitle()
        .sheet(item: $editing) { QuickChoices(index: $0.id).appAppearance() }
    }
}

/// The button being changed.
private struct QuickSlot: Identifiable { let id: Int }

private struct ActionBadge: View {
    let action: QuickAction

    var body: some View {
        Image(systemName: action.icon)
            .font(.app(size: 16, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 38, height: 38)
            .background(action.color, in: Circle())
    }
}

/// What a button can do. A sheet and not a menu: a system menu grows out of the button itself, which then was
/// gone and came back as a blur. Two columns keep it low enough to leave the example in sight.
private struct QuickChoices: View {
    let index: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let settings = AppSettings.shared
        NavigationStack {
            FittedSheet {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(QuickAction.allCases) { action in
                        let selected = settings.quickActions[index] == action
                        Button {
                            settings.quickActions = QuickAction.assign(settings.quickActions, at: index, action)
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                ActionBadge(action: action)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(action.longTitle).font(.app(size: 14, weight: .semibold)).lineLimit(2)
                                    if QuickAction.recommended.contains(action) {
                                        Text("Рекомендуем").font(.app(size: 12)).foregroundStyle(Palette.note)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 58)
                            .background(selected ? Palette.accent.opacity(0.14) : Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.accent, lineWidth: selected ? 1.5 : 0) }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 34)
            }
            .navigationTitle(tr("Кнопка \(index + 1)"))
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
        }
    }
}

/// The corner of the screen with the menu open, in its real size. The buttons fly out as they do there;
/// a tap on one changes it, a tap on the cross plays it again.
private struct QuickDemo: View {
    let change: (Int) -> Void
    @State private var out = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let actions = AppSettings.shared.quickActions
        GeometryReader { space in
            let plus = CGPoint(x: space.size.width - 48, y: space.size.height - 46)
            ZStack {
                // The tab bar under the shade.
                HStack {
                    ForEach(["house.fill", "list.bullet.rectangle.fill", "chart.pie.fill", "calendar"], id: \.self) { icon in
                        Image(systemName: icon).font(.system(size: 19)).frame(maxWidth: .infinity)
                    }
                }
                .foregroundStyle(Color.primary.opacity(0.7))
                .frame(width: max(0, space.size.width - 100), height: 56)
                .background(Color.cardBackground, in: Capsule())
                .position(x: (space.size.width - 100) / 2 + 12, y: plus.y)
                .accessibilityHidden(true)
                Color.black.opacity(0.62)
                ForEach(Array(actions.enumerated()), id: \.element) { index, action in
                    let place = QuickMenu.position(index, around: plus)
                    let away = !out && !reduceMotion
                    Button { change(index) } label: {
                        QuickButton(action: action, number: index + 1).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Кнопка \(index + 1), \(action.longTitle)")
                    .accessibilityHint("Сменить действие")
                    .scaleEffect(away ? 0.3 : 1)
                    .opacity(out ? 1 : 0)
                    .position(away ? plus : place)
                    .animation(.spring(duration: 0.45, bounce: 0.35).delay(out ? 0.06 * Double(index) : 0), value: out)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                Button(action: play) {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .semibold))
                        .rotationEffect(.degrees(out ? 45 : 0))
                        .foregroundStyle(Palette.accent)
                        .frame(width: 56, height: 56)
                        .background(Color.cardBackground, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
                .position(plus)
                .animation(.spring(duration: 0.35), value: out)
            }
            // Two buttons that trade actions trade places too, once the sheet is on its way down.
            .animation(.spring(duration: 0.45, bounce: 0.25).delay(0.15), value: actions)
        }
        .frame(height: 296)
        .background(Color.screenTop)
        .clipped()
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            out = true
        }
    }

    private func play() {
        out = false
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            out = true
        }
    }
}

private extension QuickAction {
    var color: Color { Color(light: hex, dark: hex) }
}
#endif
