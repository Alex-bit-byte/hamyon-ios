import Foundation

/// How much of the app is on screen. It changes the look only: the data and the subscription do not depend on it,
/// and it is kept on the device, not in the book.
enum AppMode: String, CaseIterable, Identifiable {
    case simple, full

    var id: String { rawValue }

    var title: String {
        switch self {
        case .simple: "Простой"
        case .full: "Полный"
        }
    }

    var icon: String {
        switch self {
        case .simple: "bolt.fill"
        case .full: "chart.pie.fill"
        }
    }

    var purpose: String {
        switch self {
        case .simple: "Просто записывать траты"
        case .full: "Вести все финансы"
        }
    }

    var points: [String] {
        switch self {
        case .simple: ["Расходы и доходы", "Частые траты в одно касание", "Траты по категориям за месяц"]
        case .full: ["Всё из простого режима", "Бюджеты, цели, долги и кредиты", "Отчёты и настройка главной"]
        }
    }

    /// The simple mode shows only the sections of «Планы» that were switched on one by one.
    func shows(_ section: PlanningSection, enabled: [String]) -> Bool {
        self == .full || enabled.contains(section.rawValue)
    }
}

extension AppSettings {
    var isSimple: Bool { mode == .simple }

    func shows(_ section: PlanningSection) -> Bool { mode.shows(section, enabled: simpleSections) }

    var showsPlanning: Bool { PlanningSection.allCases.contains { shows($0) } }

    /// The simple mode leaves out what needs the subscription. The themes are the exception: all shown, with locks.
    var hidesLocked: Bool { isSimple && !Entitlements.shared.isPlus }

    /// The buttons around the held "+".
    var shownQuickActions: [QuickAction] {
        isSimple ? QuickAction.simple(quickActions) { self.shows($0) } : quickActions
    }
}

extension QuickAction {
    /// The section of «Планы» an action belongs to.
    var section: PlanningSection? {
        switch self {
        case .debt: .debts
        case .budget: .budgets
        case .planned: .planned
        case .goal: .goals
        case .loan: .loans
        case .expense, .income, .transfer, .account, .template: nil
        }
    }

    /// The chosen actions without those of hidden sections; the free places take the plain ones.
    static func simple(_ chosen: [QuickAction], shows: (PlanningSection) -> Bool) -> [QuickAction] {
        var result: [QuickAction] = []
        for action in chosen + [.transfer, .income, .expense, .account]
        where !result.contains(action) && action != .template && (action.section.map(shows) ?? true) {
            result.append(action)
        }
        return Array(result.prefix(slots))
    }
}

extension Book {
    /// Sections with something that goes on by itself (records, reminders) even when they are hidden.
    var runningSections: [PlanningSection] {
        PlanningSection.allCases.filter { section in
            switch section {
            case .budgets: !budgets.isEmpty
            case .planned: planned.contains { nextDate(of: $0) != nil }
            case .debts: debts.contains { $0.state == .active }
            case .loans: allLoans.contains { summary(of: $0).remaining > 0 }
            case .goals, .shopping: false
            }
        }
    }
}
