import Foundation
import Observation

/// The list on the "Уведомления" screen: only what has already arrived, and not yet swiped away.
/// It remembers the schedule from the last sync, so a reminder whose time came while the app was closed
/// still lands here at the next sync.
@Observable
final class NoticeInbox {
    static let shared = NoticeInbox()

    private(set) var arrived: [Notice] = []
    private var scheduled: [Notice] = []
    private var dismissed: Set<String> = []
    private let persists: Bool

    private struct Saved: Codable {
        var arrived: [Notice]
        var scheduled: [Notice]
        var dismissed: Set<String>
    }

    private convenience init() {
        self.init(persists: !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory"))
    }

    /// `persists: false` keeps everything in memory (tests).
    init(persists: Bool) {
        self.persists = persists
        if persists, let data = UserDefaults.standard.data(forKey: "HamyonInbox"),
           let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            arrived = saved.arrived
            scheduled = saved.scheduled
            dismissed = saved.dismissed
        }
    }

    /// Moves reminders whose time has come into the list, then remembers the new schedule.
    func sync(_ book: Book, now: Date = .now, payments: Bool? = nil, debts: Bool? = nil, loans: Bool? = nil) {
        for notice in scheduled where notice.date <= now && !dismissed.contains(notice.id) && !arrived.contains(where: { $0.id == notice.id }) {
            arrived.append(notice)
        }
        // Erased or deleted things leave the list too.
        arrived.removeAll { !book.has($0.target) }
        let settings = ReminderSettings.shared
        scheduled = Reminders.notices(for: book, payments: payments ?? settings.payments, debts: debts ?? settings.debts,
                                      loans: loans ?? settings.loans, now: now)
        trim(now)
        save()
    }

    /// Alerts that fire at once (budgets).
    func add(_ notices: [Notice]) {
        for notice in notices where !dismissed.contains(notice.id) && !arrived.contains(where: { $0.id == notice.id }) {
            arrived.append(notice)
        }
        save()
    }

    func dismiss(_ id: String) {
        arrived.removeAll { $0.id == id }
        dismissed.insert(id)
        save()
    }

    /// The thing a reminder was about has been dealt with: its reminders go away.
    func dismiss(target: NoticeTarget) {
        for notice in arrived where notice.target == target { dismissed.insert(notice.id) }
        arrived.removeAll { $0.target == target }
        save()
    }

    func dismissAll() {
        for notice in arrived { dismissed.insert(notice.id) }
        arrived.removeAll()
        save()
    }

    /// Newest first.
    var list: [Notice] { arrived.sorted { $0.date > $1.date } }

    private func trim(_ now: Date) {
        let cutoff = now.addingTimeInterval(-30 * 86_400)
        arrived.removeAll { $0.date < cutoff }
        // Remember a dismissal only while its reminder can still come back.
        let known = Set(scheduled.map(\.id)).union(arrived.map(\.id))
        dismissed = dismissed.filter { known.contains($0) }
    }

    private func save() {
        guard persists else { return }
        let saved = Saved(arrived: arrived, scheduled: scheduled, dismissed: dismissed)
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "HamyonInbox") }
    }
}
