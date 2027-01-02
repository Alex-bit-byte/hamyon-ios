import SwiftUI

extension View {
    /// The first-run guide over the main screens.
    func guideTour() -> some View { modifier(GuideTourOverlay()) }

    /// Names a screen, so what belongs to it comes when it is in sight.
    func guideScreen(_ place: GuidePlace) -> some View { modifier(GuideScreen(place: place)) }

    /// What the guide points at. Measured only during these steps, so scrolling costs nothing. Kept under the first of them.
    func guideMark(_ steps: GuideStep...) -> some View { background { GuideMark(steps: steps) } }
}

extension GuideStep {
    /// The page of the statistics this step tells about.
    var page: StatisticsPage? {
        switch self {
        case .balancePage: .balance
        case .spendingPage: .spending
        case .flowPage: .flow
        case .reportPage, .period: .report
        default: nil
        }
    }
}

private struct GuideScreen: ViewModifier {
    let place: GuidePlace
    @State private var token = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { Guide.shared.appeared(place, token: token) }
            .onDisappear { Guide.shared.disappeared(place, token: token) }
    }
}

private struct GuideMark: View {
    let steps: [GuideStep]

    var body: some View {
        if let current = Guide.shared.step, let key = steps.first, steps.contains(current) {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { GuideMarks.shared.frames[key] = $0 }
        }
    }
}

@Observable
private final class GuideMarks {
    static let shared = GuideMarks()
    var frames: [GuideStep: CGRect] = [:]
}

private struct GuideTourOverlay: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var addingAccount = false
    @State private var accountsBefore = 0
    @State private var enteringBalance = false
    @State private var balanceSaved = false
    /// The items of the tab bar, in the window.
    @State private var plus: CGRect?
    @State private var tabs: [GuideTour: CGRect] = [:]
    /// The button of the header; SwiftUI does not tell where it is.
    @State private var calendarButton: CGRect?
    @State private var held = false
    @State private var offeringDemo = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let guide = Guide.shared

    private var single: Bool { store.book.sortedAccounts().count == 1 }

    /// The account the app made still stands at zero.
    private var cashUntouched: Bool { store.book.records.isEmpty && store.book.accounts.first?.initialBalance == 0 }

    /// The known screen in sight, nil while something else is opened.
    private var screen: GuidePlace? {
        let places: [GuidePlace] = switch router.tab {
        case .home: [.home]
        case .records: [.records]
        case .statistics: [.statistics]
        // What is opened inside goes first.
        case .planning: [.budgets, .plans]
        case .settings, .add: []
        }
        return places.first { guide.isShown($0) }
    }

    /// The part to begin on the screen in sight.
    private var waiting: GuideTour? {
        guard let tour = GuideTour.allCases.first(where: { $0.place == screen }), guide.pending.contains(tour), guide.step?.tour != tour else { return nil }
        return tour
    }

    private var menuOpen: Bool {
        #if os(iOS)
        QuickMenu.shared.open
        #else
        false
        #endif
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                // Hidden while the user is somewhere else, and there again on the way back.
                if let step = guide.step, screen == step.place {
                    GeometryReader { area in
                        let frame = area.frame(in: .global)
                        let origin = frame.origin
                        page(step, hole: hole(step, bottom: frame.maxY)?.offsetBy(dx: -origin.x, dy: -origin.y), size: area.size)
                    }
                    .ignoresSafeArea()
                    // The quick buttons come up in the same place.
                    .opacity(menuOpen ? 0 : 1)
                    // Gone at once: while it fades it still takes the taps meant for the screen.
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.15))))
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.45, bounce: 0.1), value: guide.step)
            .task(id: waiting) {
                guard let tour = waiting else { return }
                try? await Task.sleep(for: guide.hurried ? .milliseconds(600) : tour.delay)
                // Not over an open form or the lock.
                while !Task.isCancelled, covered { try? await Task.sleep(for: .milliseconds(500)) }
                guard !Task.isCancelled else { return }
                findItems()
                guide.start(tour, skipping: skipped)
            }
            .task(id: guide.step) {
                guard guide.step != nil else { return }
                findItems()
                // Once more when a shrunken bar has finished opening.
                try? await Task.sleep(for: .milliseconds(600))
                if !Task.isCancelled { findItems() }
            }
            .task(id: guide.offersDemo) {
                guard guide.offersDemo else { return }
                try? await Task.sleep(for: .milliseconds(700))
                while !Task.isCancelled, covered { try? await Task.sleep(for: .milliseconds(500)) }
                guard !Task.isCancelled else { return }
                guide.demoOffered()
                offeringDemo = !store.showsDemo
            }
            .appDialog(isPresented: $offeringDemo,
                       title: tr("Показать на демо-данных?"),
                       message: tr("Придуманные счета, траты и планы за три месяца. Ваши данные останутся как есть, а демо удаляется одной кнопкой на главной."),
                       choices: [DialogChoice(title: tr("Показать демо-данные"), icon: "sparkles", kind: .primary) {
                           store.showDemo()
                           router.resetToHome()
                       }])
            // The form opened by the pull is closed: go on.
            .onChange(of: router.editor == nil) { _, closed in if closed, guide.step == .pull { guide.next() } }
            #if os(iOS)
            .onChange(of: guide.step, initial: true) { _, step in
                held = false
                QuickMenu.shared.practice = step == .hold
            }
            .onChange(of: QuickMenu.shared.open) { was, now in if was, !now, guide.step == .hold { held = true } }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                guard guide.step != nil else { return }
                Task { try? await Task.sleep(for: .milliseconds(500)); findItems() }
            }
            #endif
            .entryPanel(isPresented: $addingAccount, height: 640, onDismiss: {
                if store.book.accounts.count > accountsBefore { guide.next() }
            }) {
                AccountScreen(account: nil).appAppearance()
            }
            .entryPanel(isPresented: $enteringBalance, height: 640, onDismiss: {
                if balanceSaved { balanceSaved = false; guide.next() }
            }) {
                GuideBalance { balanceSaved = true }.appAppearance()
            }
    }

    /// Something is open over the main screen.
    private var covered: Bool {
        if router.editor != nil || AppLock.shared.locked || AppLock.shared.veiled { return true }
        #if os(iOS)
        return TabBarItems.covered || QuickMenu.shared.open
        #else
        return false
        #endif
    }

    /// Steps that make no sense on this device or with this book.
    private var skipped: Set<GuideStep> {
        var result: Set<GuideStep> = cashUntouched ? [] : [.balance]
        // No way to a part already seen.
        result.formUnion(GuideStep.allCases.filter { step in step.leadsTo.map { !guide.pending.contains($0) } ?? false })
        // Those who have several know how to make them.
        if !single { result.insert(.account) }
        // Taken off Home, or nothing to turn.
        let charts = AppSettings.shared.homeCharts.filter { Entitlements.shared.allows(chart: $0) }
        if !store.book.widgets.contains(.balanceTrend) || charts.count < 2 { result.insert(.carousel) }
        // Neither the pull nor the quick buttons are there with VoiceOver.
        if voiceOver { result.formUnion([.pull, .hold, .openBudgets, .sectionPull]) }
        #if os(macOS)
        result.formUnion([.pull, .hold, .openBudgets, .sectionPull])
        #else
        if plus == nil { result.insert(.hold) }
        #endif
        return result
    }

    private func findItems() {
        #if os(iOS)
        plus = TabBarItems.plus()
        tabs[.records] = TabBarItems.item(tr("Записи"))
        tabs[.statistics] = TabBarItems.item(tr("Статистика"))
        tabs[.plans] = TabBarItems.item(tr("Планы"))
        if screen == .records { calendarButton = TabBarItems.headerButton() }
        #endif
    }

    private func hole(_ step: GuideStep, bottom: CGFloat) -> CGRect? {
        let frames = GuideMarks.shared.frames
        switch step {
        case .cash: return frames[single ? .cash : .balance]?.insetBy(dx: single ? -4 : -8, dy: single ? -4 : -8)
        case .account: return frames[step]?.insetBy(dx: -4, dy: -4)
        case .balance: return frames[step]?.insetBy(dx: -8, dy: -8)
        case .pull, .sectionPull: return nil
        case .hold: return plus?.insetBy(dx: -6, dy: -6)
        case .toRecords, .toStatistics, .toPlans: return step.leadsTo.flatMap { tabs[$0] }?.insetBy(dx: -4, dy: -4)
        case .calendar:
            guard let frame = calendarButton else { return nil }
            return CGRect(x: frame.midX - 26, y: frame.midY - 26, width: 52, height: 52)
        case .days: return frames[step]?.insetBy(dx: -8, dy: -4)
        case .balancePage, .spendingPage, .flowPage, .reportPage:
            // The choice of pages with the page under it, down to the card.
            guard let picker = frames[.balancePage] else { return nil }
            return CGRect(x: picker.minX + 6, y: picker.minY, width: picker.width - 12, height: max(picker.height, bottom - Self.cardRoom - picker.minY))
        case .setup, .openBudgets: return frames[step]?.insetBy(dx: -4, dy: -4)
        case .carousel, .sections: return frames[step]?.insetBy(dx: -8, dy: -8)
        case .period: return frames[step]?.insetBy(dx: -6, dy: -6)
        }
    }

    /// What the card takes at the bottom of the screen.
    private static let cardRoom: CGFloat = 275

    // MARK: The page

    private func page(_ step: GuideStep, hole: CGRect?, size: CGSize) -> some View {
        let radius: CGFloat = [.cash, .balance, .account, .carousel, .setup, .days, .sections, .openBudgets].contains(step) || step.page != nil ? 24 : 40
        let pulling = step == .pull || step == .sectionPull
        // The card goes where there is more room.
        let above = hole.map { $0.minY > size.height - $0.maxY } ?? false
        // What is too tall leaves no room on either side: the card lies over its lower end.
        let room = hole.map { above ? $0.minY : size.height - $0.maxY } ?? size.height
        let low = pulling || (hole != nil && room < 280)
        return ZStack {
            GuideShade(hole: hole, radius: radius)
                .fill(.black.opacity(pulling ? 0.5 : 0.62), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // Nothing under the guide is pressed by accident, but a tap on what is shown does the step.
            // The "+" is held through the window; the pull is done on the screen itself.
            // The carousel is turned for real, through the window.
            Color.clear.contentShape(GuideShade(hole: step == .carousel ? hole : nil, radius: radius), eoFill: true)
                .onTapGesture { point in if step != .hold, let hole, hole.contains(point) { act(step) } }
                .allowsHitTesting(!pulling)
                .accessibilityHidden(true)
            if let hole {
                GuideRing(radius: min(radius, hole.height / 2))
                    .frame(width: hole.width, height: hole.height)
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if pulling {
                GuideHand()
                    .position(x: size.width / 2, y: size.height * 0.3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            card(step)
                .id(step)
                .transition(.opacity)
                .padding(.horizontal, 20)
                .padding(.bottom, low ? 40 : above ? max(0, size.height - (hole?.minY ?? 0)) + 18 : 0)
                .padding(.top, !above && !low ? hole.map { $0.maxY + 18 } ?? 0 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: low || above ? .bottom : hole == nil ? .center : .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func card(_ step: GuideStep) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Шаг \((guide.steps.firstIndex(of: step) ?? 0) + 1) из \(guide.steps.count)")
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                Spacer()
                Button("Пропустить гид") { guide.skipAll() }
                    .buttonStyle(.plain)
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.note)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
            }
            Text(title(step)).font(.app(size: 21, weight: .bold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) {
                if step == .cash, single, let account = store.book.sortedAccounts().first {
                    Text(account.name).font(.app(size: 28, weight: .bold)).foregroundStyle(Palette.accent)
                }
                Text(text(step)).font(.app(size: 15)).foregroundStyle(Palette.note)
            }
            Button { act(step) } label: { PrimaryLabel(title: button(step)) }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
            if step == .account || step == .balance {
                Button("Позже") { guide.next() }
                    .buttonStyle(.plain)
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .contentShape(Rectangle())
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .frame(maxWidth: 440)
    }

    private func act(_ step: GuideStep) {
        switch step {
        case .account:
            accountsBefore = store.book.accounts.count
            addingAccount = true
        case .balance: enteringBalance = true
        case .toRecords: guide.next(); router.select(.records)
        case .toStatistics: guide.next(); router.select(.statistics)
        case .toPlans: guide.next(); router.select(.planning)
        case .openBudgets: guide.next(); router.planningPath.append(PlanningSection.budgets)
        default: guide.next()
        }
    }

    private func title(_ step: GuideStep) -> String {
        switch step {
        case .cash: single ? tr("У вас уже есть счёт") : tr("Ваши счета")
        case .account: tr("Создайте ещё один")
        case .balance: tr("Сколько у вас наличных?")
        case .carousel: tr("Графики листаются")
        case .pull: tr("Потяните экран вниз")
        case .hold: held ? tr("Получилось!") : tr("Зажмите «+»")
        case .setup: tr("Настройте главную")
        case .toRecords: tr("Откройте «Записи»")
        case .toStatistics: tr("Откройте «Статистику»")
        case .toPlans: tr("Откройте «Планы»")
        case .calendar: tr("Календарь трат")
        case .days: tr("Траты по дням")
        case .balancePage, .spendingPage, .flowPage, .reportPage: step.page?.title ?? ""
        case .period: tr("Период")
        case .sections: tr("Всё для планов")
        case .openBudgets: tr("Зайдите в «Бюджеты»")
        case .sectionPull: tr("Потяните вниз")
        }
    }

    /// One line each: the guide is read on the go.
    private func text(_ step: GuideStep) -> String {
        switch step {
        case .cash: single ? onlyAccount : tr("Нажмите на счёт: внутри записи и остаток.")
        case .account: tr("Например, для карты или сбережений.")
        case .balance: tr("Иначе первая трата даст минус.")
        case .carousel: tr("Проведите вбок: там ещё графики.")
        case .pull: tr("Так быстрее всего добавить запись.")
        case .hold: held ? tr("Кнопки можно сменить в настройках.") : tr("И ведите палец к кнопке. Это проба.")
        case .setup: tr("Что показывать и в каком порядке.")
        case .toRecords: tr("Там все траты и доходы.")
        case .toStatistics: tr("Там видно, куда уходят деньги.")
        case .toPlans: tr("Там бюджеты, платежи, цели и долги.")
        case .calendar: tr("Покажет траты за каждый день.")
        case .days: tr("Нажмите на день, чтобы увидеть записи.")
        case .balancePage: tr("Как меняется сумма на ваших счетах.")
        case .spendingPage: tr("На что уходят и откуда приходят деньги.")
        case .flowPage: tr("Доходы, долги и бюджет по месяцам.")
        case .reportPage: tr("Сравнение с прошлым таким же периодом.")
        case .period: tr("Неделя, месяц, год или свои даты.")
        case .sections: tr("Лимиты, платежи, накопления и долги.")
        case .openBudgets: tr("Попробуйте добавить новый бюджет.")
        case .sectionPull: tr("Добавит бюджет. Так и в целях, и в долгах.")
        }
    }

    private var onlyAccount: String {
        guard let account = store.book.sortedAccounts().first else { return "" }
        return account.kind == .cash ? tr("Деньги, которые у вас на руках.") : tr("Здесь виден его остаток.")
    }

    private func button(_ step: GuideStep) -> String {
        switch step {
        case .account: tr("Создать счёт")
        case .balance: tr("Указать остаток")
        case .toRecords, .toStatistics, .toPlans, .openBudgets: tr("Открыть")
        case .calendar: tr("Показать")
        default: step == guide.steps.last ? tr("Понятно") : tr("Дальше")
        }
    }
}

/// A finger drawing the screen down, over and over.
private struct GuideHand: View {
    @State private var down = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "hand.point.up.left.fill").font(.system(size: 46))
            Image(systemName: "chevron.compact.down").font(.system(size: 34, weight: .semibold))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
        .offset(y: reduceMotion ? 0 : down ? 60 : -50)
        .opacity(reduceMotion ? 1 : down ? 0.25 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: false)) { down = true }
        }
    }
}

/// The shade with a window cut in it.
private struct GuideShade: Shape {
    var hole: CGRect?
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if let hole {
            let radius = min(radius, hole.height / 2)
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        }
        return path
    }
}

/// The outline of the window, breathing softly.
private struct GuideRing: View {
    let radius: CGFloat
    @State private var wide = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.strokeBorder(.white, lineWidth: 2.5)
            .background {
                shape.stroke(.white.opacity(wide ? 0 : 0.6), lineWidth: 3)
                    .padding(wide ? -10 : 0)
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.3).repeatForever(autoreverses: false)) { wide = true }
            }
    }
}

/// What is really on the first account, asked by the guide.
private struct GuideBalance: View {
    let onSaved: () -> Void
    @Environment(Store.self) private var store
    @State private var text = ""
    private let close = SheetCloser()

    var body: some View {
        FormChrome {
            VStack(spacing: 14) {
                WizardQuestion(tr("Сколько у вас наличных?"), hint: tr("Можно примерно. Карты добавите позже."))
                    .padding(.horizontal, 16)
                WizardAmount(text: $text, currency: store.book.accounts.first?.currency ?? store.book.baseCurrency)
                Button(action: save) { PrimaryLabel(title: tr("Сохранить")) }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .disabled(amount == nil)
                    .opacity(amount == nil ? 0.5 : 1)
                    .padding(.horizontal, 16)
            }
            .padding(.vertical, 12)
            .background { AppBackground() }
            .formChrome(tr("Остаток")) {
                Button("Отмена") { close() }
            } confirm: { EmptyView() }
        }
    }

    private var amount: Minor? { Money.parse(text) }

    private func save() {
        guard let amount, var account = store.book.accounts.first else { return }
        account.initialBalance += amount - store.book.balance(of: account.id)
        store.save(account)
        onSaved()
        close()
    }
}

/// A note shown once inside a screen. Takes no place when it is not due.
struct GuideTipCard: View {
    let tip: GuideTip

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: tip.icon)
                .font(.app(size: 18, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(tip.title).font(.app(size: 15, weight: .bold))
                Text(tip.text).font(.app(size: 14)).foregroundStyle(Palette.note)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { withAnimation(.easeOut(duration: 0.25)) { Guide.shared.dismiss(tip) } } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.note)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Скрыть подсказку")
        }
    }

    static func due(_ tip: GuideTip) -> Bool { Guide.shared.due(tip) }
}
