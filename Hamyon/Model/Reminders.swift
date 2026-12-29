import Foundation
import Observation
import SwiftUI
import UserNotifications

/// Which reminders the user wants, kept on the device. All are off until the user agrees to them.
@Observable
final class ReminderSettings {
    static let shared: ReminderSettings = {
        guard LaunchArguments.contains("-HamyonInMemory") else { return ReminderSettings(defaults: .standard) }
        // Tests and demos have payment reminders on; the offer comes only when it is asked for.
        let settings = ReminderSettings(defaults: nil)
        settings.settle(isSetUp: !LaunchArguments.contains("-HamyonReminderOffer"))
        return settings
    }()

    /// nil keeps everything in memory.
    private let defaults: UserDefaults?

    var payments: Bool { didSet { defaults?.set(payments, forKey: "HamyonRemindPayments") } }
    var debts: Bool { didSet { defaults?.set(debts, forKey: "HamyonRemindDebts") } }
    var budgets: Bool { didSet { defaults?.set(budgets, forKey: "HamyonRemindBudgets") } }
    var loans: Bool { didSet { defaults?.set(loans, forKey: "HamyonRemindLoans") } }
    /// Whether the user has answered the offer that follows the choice of the main currency.
    var offered: Bool { didSet { defaults?.set(offered, forKey: "HamyonRemindersOffered") } }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        func saved(_ key: String) -> Bool? { defaults?.object(forKey: key) as? Bool }
        payments = saved("HamyonRemindPayments") ?? false
        debts = saved("HamyonRemindDebts") ?? false
        budgets = saved("HamyonRemindBudgets") ?? false
        loans = saved("HamyonRemindLoans") ?? false
        offered = saved("HamyonRemindersOffered") ?? true
    }

    /// The first launch of a build with the offer. In earlier builds payments and loans were on from the start:
    /// who already keeps a book goes on getting them and is not asked; a new user is asked.
    func settle(isSetUp: Bool) {
        guard defaults?.object(forKey: "HamyonRemindersOffered") == nil else { return }
        if isSetUp {
            payments = defaults?.object(forKey: "HamyonRemindPayments") as? Bool ?? true
            loans = defaults?.object(forKey: "HamyonRemindLoans") as? Bool ?? true
        }
        offered = isSetUp
    }

    func turnAllOn() { (payments, debts, budgets, loans) = (true, true, true, true) }

    /// After «Стереть всё» the app begins as on a new device.
    func reset() { (payments, debts, budgets, loans, offered) = (false, false, false, false, false) }
}

extension Binding where Value == Bool {
    /// For the «Напоминать» switch of one payment or loan: turned on by hand, it also turns on that kind of reminders,
    /// otherwise nothing would come.
    func turningOn(_ kind: ReferenceWritableKeyPath<ReminderSettings, Bool>) -> Binding<Bool> {
        Binding(get: { wrappedValue }, set: { on in
            wrappedValue = on
            if on { ReminderSettings.shared[keyPath: kind] = true }
        })
    }
}

/// One notification to show at a time.
/// What a notification leads to when it is tapped.
enum NoticeTarget: Hashable, Codable {
    case payment(UUID), loan(UUID), debt(UUID), budget(UUID)

    var key: String {
        switch self {
        case .payment(let id): return "payment:\(id)"
        case .loan(let id): return "loan:\(id)"
        case .debt(let id): return "debt:\(id)"
        case .budget(let id): return "budget:\(id)"
        }
    }

    init(from decoder: Decoder) throws {
        let key = try decoder.singleValueContainer().decode(String.self)
        guard let value = NoticeTarget(key: key) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown target"))
        }
        self = value
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(key)
    }

    init?(key: String) {
        let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { return nil }
        switch parts[0] {
        case "payment": self = .payment(id)
        case "loan": self = .loan(id)
        case "debt": self = .debt(id)
        case "budget": self = .budget(id)
        default: return nil
        }
    }
}

extension Book {
    /// Whether the thing a notification is about is still in the book: after a reset or a deletion it is not.
    func has(_ target: NoticeTarget) -> Bool {
        switch target {
        case .payment(let id): planned.contains { $0.id == id }
        case .loan(let id): loan(id) != nil
        case .debt(let id): debts.contains { $0.id == id }
        case .budget(let id): budgets.contains { $0.id == id }
        }
    }
}

struct Notice: Equatable, Codable {
    let id: String
    let target: NoticeTarget
    let date: Date
    let title: String
    let body: String
}

enum Reminders {
    /// The system keeps at most 64 pending notifications per app; leave room for the immediate ones.
    static let limit = 60

    /// Reminders for planned payments (the day before at 10:00 and on the day at 9:00) and debt due dates,
    /// for the next 60 days, earliest first.
    static func notices(for book: Book, payments: Bool = true, debts: Bool = true, loans: Bool = true, now: Date = .now) -> [Notice] {
        let calendar = AppCalendar.current
        let horizon = DateRange(start: now, end: calendar.date(byAdding: .day, value: 60, to: now) ?? now)
        var result: [Notice] = []

        func at(_ day: Date, hour: Int, minute: Int = 0, dayOffset: Int) -> Date? {
            guard let shifted = calendar.date(byAdding: .day, value: dayOffset, to: day.startOfDay) else { return nil }
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: shifted)
        }

        if payments {
            for payment in book.planned where payment.remind {
                let wide = DateRange(start: now.startOfDay, end: horizon.end)
                for date in book.occurrences(of: payment, in: wide).prefix(3) {
                    let amount = Money.format(payment.amount, book.currency(of: payment.accountID))
                    let action = payment.autoConfirm ? tr("запишется сам") : tr("подтвердите в «Планах»")
                    if payment.remindsDayBefore, let before = at(date, hour: payment.reminderMinutes / 60, minute: payment.reminderMinutes % 60, dayOffset: -1), horizon.contains(before) {
                        result.append(Notice(id: "payment.\(payment.id).\(Int(date.timeIntervalSince1970)).before", target: .payment(payment.id), date: before,
                                             title: tr("Завтра: \(payment.name)"), body: "\(amount), \(action)."))
                    }
                    if payment.remindsOnDay, let onDay = at(date, hour: payment.reminderMinutes / 60, minute: payment.reminderMinutes % 60, dayOffset: 0), horizon.contains(onDay) {
                        result.append(Notice(id: "payment.\(payment.id).\(Int(date.timeIntervalSince1970)).day", target: .payment(payment.id), date: onDay,
                                             title: tr("Сегодня: \(payment.name)"), body: "\(amount), \(action)."))
                    }
                }
            }
        }

        if loans {
            for loan in book.allLoans where loan.remind {
                let currency = book.currency(of: loan.accountID)
                for installment in book.summary(of: loan).schedule.filter({ !$0.isPaid }).prefix(3) {
                    let amount = Money.format(installment.payment, currency)
                    let action = loan.autoPay ? tr("спишется сам") : tr("подтвердите в «Планах»")
                    if let before = at(installment.date, hour: 10, dayOffset: -1), horizon.contains(before) {
                        result.append(Notice(id: "loan.\(loan.id).\(installment.index).before", target: .loan(loan.id), date: before,
                                             title: tr("Завтра платёж по кредиту"), body: "\(loan.name): \(amount), \(action)."))
                    }
                    if let onDay = at(installment.date, hour: 9, dayOffset: 0), horizon.contains(onDay) {
                        result.append(Notice(id: "loan.\(loan.id).\(installment.index).day", target: .loan(loan.id), date: onDay,
                                             title: tr("Сегодня платёж по кредиту"), body: "\(loan.name): \(amount), \(action)."))
                    }
                }
            }
        }

        if debts {
            for debt in book.debts where debt.state == .active {
                guard let due = debt.dueDate else { continue }
                let left = Money.format(book.remaining(debt), book.currency(of: debt.accountID))
                let who = debt.direction == .lent ? tr("\(debt.person) должен вернуть \(left)") : tr("Вернуть \(debt.person): \(left)")
                if let before = at(due, hour: 10, dayOffset: -1), horizon.contains(before) {
                    result.append(Notice(id: "debt.\(debt.id).before", target: .debt(debt.id), date: before, title: tr("Завтра срок долга"), body: who))
                }
                if let onDay = at(due, hour: 9, dayOffset: 0), horizon.contains(onDay) {
                    result.append(Notice(id: "debt.\(debt.id).day", target: .debt(debt.id), date: onDay, title: tr("Сегодня срок долга"), body: who))
                }
            }
        }

        return Array(result.sorted { $0.date < $1.date }.prefix(limit))
    }

    /// Whether a waiting notification comes from the schedule, so it is replaced when the schedule is made again.
    /// Budget alerts are not in it: they are sent once and must get through.
    static func isScheduled(_ identifier: String) -> Bool {
        identifier.hasPrefix("hamyon.") && !identifier.hasPrefix("hamyon.budget.")
    }

    /// Budgets that a change pushed over their warning share or over the limit: one line each.
    static func budgetAlerts(before: Book, after: Book, now: Date = .now) -> [Notice] {
        after.budgets.compactMap { budget in
            guard let old = before.budgets.first(where: { $0.id == budget.id }) else { return nil }
            let was = before.status(of: old, at: now)
            let is_ = after.status(of: budget, at: now)
            guard is_.range.contains(now) else { return nil }
            let warn = Double(budget.alertPercent) / 100
            let currency = after.baseCurrency
            // The period is a part of the identifier: next month's alert is another one.
            let id = "budget.\(budget.id).\(Int(is_.range.start.timeIntervalSince1970))"
            if was.progress <= 1, is_.progress > 1 {
                return Notice(id: id + ".over", target: .budget(budget.id), date: now, title: tr("Бюджет «\(budget.name)» превышен"),
                              body: tr("Потрачено \(Money.format(is_.spent, currency)) из \(Money.format(is_.limit, currency))."))
            }
            if was.progress < warn, is_.progress >= warn, is_.progress <= 1 {
                return Notice(id: id + ".warn", target: .budget(budget.id), date: now, title: tr("Бюджет «\(budget.name)»: \(Int((is_.progress * 100).rounded())) %"),
                              body: tr("Осталось \(Money.format(is_.remaining, currency))."))
            }
            return nil
        }
    }
}

/// Puts the reminders into the system's notification queue.
final class Notifier {
    static let shared = Notifier()
    private let center = UNUserNotificationCenter.current()
    private var pending: Task<Void, Never>?
    /// Called when the user taps a delivered notification.
    var onOpen: (() -> Void)? {
        didSet { if opened, let onOpen { opened = false; onOpen() } }
    }
    /// A notification was tapped before the app was ready to react (launch from a notification).
    fileprivate var opened = false
    private lazy var responder = Responder(owner: self)

    /// Starts listening for taps on notifications.
    func listen() { center.delegate = responder }

    fileprivate final class Responder: NSObject, UNUserNotificationCenterDelegate {
        unowned let owner: Notifier
        init(owner: Notifier) { self.owner = owner }

        func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
            await MainActor.run {
                if let open = owner.onOpen { open() } else { owner.opened = true }
            }
        }

        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
            [.banner, .sound]
        }
    }

    /// Called after every change of the book (and at launch, with `before` nil).
    func bookChanged(before: Book?, after: Book) {
        let settings = ReminderSettings.shared
        if let before, settings.budgets {
            let alerts = Reminders.budgetAlerts(before: before, after: after)
            if !alerts.isEmpty {
                NoticeInbox.shared.add(alerts)
                Task { await self.deliver(alerts, now: true) }
            }
        }
        // At once: after a reset the app may be closed before the new schedule is made.
        Task { await self.clearOrphans(after) }
        // Many edits in a row reschedule once.
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self.reschedule(after)
        }
    }

    /// Takes back the notifications, waiting and already shown, about things that are no longer in the book.
    private func clearOrphans(_ book: Book) async {
        func isOrphan(_ request: UNNotificationRequest) -> Bool {
            guard let key = request.content.userInfo["target"] as? String, let target = NoticeTarget(key: key) else { return false }
            return !book.has(target)
        }
        let waiting = await center.pendingNotificationRequests().filter(isOrphan).map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: waiting)
        let shown = await center.deliveredNotifications().map(\.request).filter(isOrphan).map(\.identifier)
        center.removeDeliveredNotifications(withIdentifiers: shown)
    }

    func reschedule(_ book: Book) async {
        let settings = ReminderSettings.shared
        let notices = Reminders.notices(for: book, payments: settings.payments, debts: settings.debts, loans: settings.loans)
        NoticeInbox.shared.sync(book)
        let old = await center.pendingNotificationRequests().map(\.identifier).filter(Reminders.isScheduled)
        center.removePendingNotificationRequests(withIdentifiers: old)
        await deliver(notices, now: false)
    }

    /// Asks once; later calls return the stored answer.
    func authorized() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        switch status {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default: return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    /// The user has said no to the system's question; it will not be asked again.
    func isForbidden() async -> Bool { await center.notificationSettings().authorizationStatus == .denied }

    private func deliver(_ notices: [Notice], now: Bool) async {
        guard !notices.isEmpty, await authorized() else { return }
        let calendar = AppCalendar.current
        for notice in notices {
            let content = UNMutableNotificationContent()
            content.title = notice.title
            content.body = notice.body
            content.sound = .default
            content.userInfo = ["target": notice.target.key]
            let trigger: UNNotificationTrigger
            if now {
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            } else {
                guard notice.date > Date.now.addingTimeInterval(5) else { continue }
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: notice.date)
                trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            }
            try? await center.add(UNNotificationRequest(identifier: "hamyon." + notice.id, content: content, trigger: trigger))
        }
    }
}
