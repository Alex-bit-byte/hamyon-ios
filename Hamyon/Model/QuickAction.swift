import Foundation

/// What a button of the quick access (hold the "+") does. The same set as on Android.
enum QuickAction: String, CaseIterable, Identifiable {
    case expense, income, transfer, debt, budget, planned, goal, loan, account, template

    static let slots = 3
    /// What is written often. An expense already opens with a plain tap.
    static let recommended: [QuickAction] = [.transfer, .income, .debt]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .expense: tr("Расход")
        case .income: tr("Доход")
        case .transfer: tr("Перевод")
        case .debt: tr("Долг")
        case .budget: tr("Бюджет")
        case .planned: tr("Платёж")
        case .goal: tr("Цель")
        case .loan: tr("Кредит")
        case .account: tr("Счёт")
        case .template: tr("Шаблон")
        }
    }

    var longTitle: String {
        switch self {
        case .expense, .income, .transfer: title
        case .debt: tr("Новый долг")
        case .budget: tr("Новый бюджет")
        case .planned: tr("Плановый платёж")
        case .goal: tr("Новая цель")
        case .loan: tr("Новый кредит")
        case .account: tr("Новый счёт")
        case .template: tr("Запись из шаблона")
        }
    }

    var icon: String {
        switch self {
        case .expense: "arrow.up.right"
        case .income: "arrow.down.left"
        case .transfer: "arrow.left.arrow.right"
        case .debt: "person.2.fill"
        case .budget: "gauge.with.dots.needle.33percent"
        case .planned: "calendar.badge.clock"
        case .goal: "flag.fill"
        case .loan: "percent"
        case .account: "wallet.bifold.fill"
        case .template: "doc.on.doc.fill"
        }
    }

    var hex: UInt32 {
        switch self {
        case .expense: 0xDC5845
        case .income: 0x2E9E6B
        case .transfer: 0x7C5CD6
        case .debt: 0xC98A1B
        case .budget: 0x0F9D96
        case .planned: 0x5B7488
        case .goal: 0x3B7DD8
        case .loan: 0xC0443E
        case .account: 0x4E9A66
        case .template: 0x8C5A3C
        }
    }

    /// From the saved line: unknown names and repeats are dropped, free places take the recommended ones.
    static func parse(_ saved: String) -> [QuickAction] {
        var result: [QuickAction] = []
        for action in saved.split(separator: ",").compactMap({ QuickAction(rawValue: String($0)) }) + recommended + allCases
        where !result.contains(action) {
            result.append(action)
        }
        return Array(result.prefix(slots))
    }

    static func format(_ actions: [QuickAction]) -> String { actions.map(\.rawValue).joined(separator: ",") }

    /// Puts an action on a button; one that is already on another button trades places with it.
    static func assign(_ actions: [QuickAction], at index: Int, _ action: QuickAction) -> [QuickAction] {
        var next = actions
        if let other = next.firstIndex(of: action) { next[other] = next[index] }
        next[index] = action
        return next
    }
}
