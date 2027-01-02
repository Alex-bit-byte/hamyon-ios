import Foundation

/// A day in the life of a debt.
struct DebtEvent: Identifiable {
    enum Kind: Equatable {
        case opened
        /// The day to pay back, only while the debt is open.
        case due
        case repaid(Record)
        /// Forgiven, or closed by hand with something still left.
        case settled
    }

    let debt: Debt
    let date: Date
    let kind: Kind

    /// Whole days from today; negative once the day has passed.
    func daysLeft(now: Date = .now) -> Int {
        AppCalendar.current.dateComponents([.day], from: now.startOfDay, to: date.startOfDay).day ?? 0
    }

    var id: String {
        switch kind {
        case .opened: "\(debt.id).opened"
        case .due: "\(debt.id).due"
        case .repaid(let record): "\(record.id)"
        case .settled: "\(debt.id).settled"
        }
    }
}

extension Debt {
    /// Changes the state and remembers when it stopped being open.
    mutating func setState(_ state: DebtState, at date: Date = .now) {
        self.state = state
        settledAt = state == .active ? nil : date
    }
}

extension Book {
    /// Debts whose person or note has `text` in it; all of them for an empty text.
    func debts(matching text: String) -> [Debt] {
        let needle = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return debts }
        return debts.filter { "\($0.person) \($0.note)".lowercased().contains(needle) }
    }

    /// What happens with `debts` in `range`, by date.
    func events(of debts: [Debt], in range: DateRange) -> [DebtEvent] {
        debts.flatMap { debt in
            var events = [DebtEvent(debt: debt, date: debt.date, kind: .opened)]
            if debt.state == .active, let due = debt.dueDate { events.append(DebtEvent(debt: debt, date: due, kind: .due)) }
            events += repayments(of: debt).map { DebtEvent(debt: debt, date: $0.date, kind: .repaid($0)) }
            // A debt paid in full ends with its last repayment. Older files have no date: the last change stands for it.
            if debt.state == .forgiven || (debt.state == .closed && remaining(debt) > 0), let date = debt.settledAt ?? debt.modified {
                events.append(DebtEvent(debt: debt, date: date, kind: .settled))
            }
            return events
        }
        .filter { range.contains($0.date) }
        .sorted { ($0.date, $0.debt.person) < ($1.date, $1.debt.person) }
    }

    /// The days to pay back of the open debts, the earliest first, so overdue ones lead.
    func dueEvents(of debts: [Debt]) -> [DebtEvent] {
        debts.filter { $0.state == .active }
            .compactMap { debt in debt.dueDate.map { DebtEvent(debt: debt, date: $0, kind: .due) } }
            .sorted { ($0.date.startOfDay, $0.debt.person) < ($1.date.startOfDay, $1.debt.person) }
    }
}
