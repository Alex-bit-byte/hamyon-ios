import SwiftUI

extension DebtEvent {
    var title: String {
        switch kind {
        case .opened: debt.direction.verb
        case .due: tr("Срок возврата")
        case .repaid: tr("Возврат")
        case .settled: debt.state == .forgiven ? tr("Прощён") : tr("Закрыт")
        }
    }

    var icon: String {
        switch kind {
        case .opened, .due: debt.direction == .lent ? "arrow.up.forward" : "arrow.down.backward"
        case .repaid: "arrow.uturn.backward"
        case .settled: debt.state == .forgiven ? "heart.fill" : "checkmark.seal.fill"
        }
    }

    var isOverdue: Bool { kind == .due && date < Date.now.startOfDay }

    var tint: Color {
        switch kind {
        case .due where isOverdue: Palette.expense
        case .opened, .due: debt.direction == .lent ? Palette.loan : Palette.balance
        case .repaid: Palette.income
        case .settled: debt.state == .forgiven ? AppColors.color(2) : Palette.note
        }
    }

    /// Which of several events of one day gives the tile its icon.
    fileprivate var weight: Int {
        switch kind {
        case .opened: 0
        case .repaid: 1
        case .settled: 2
        case .due: 3
        }
    }
}

/// A month of debts: bright tiles are the days to pay back, pale ones are when money was lent, borrowed or returned
/// and when a debt was forgiven.
struct DebtsCalendar: View {
    @Binding var month: Period
    let events: [DebtEvent]
    @Binding var selected: Date?

    var body: some View {
        TileCalendar(month: $month, tiles: Dictionary(grouping: events) { $0.date.startOfDay }.mapValues { items in
            let main = items.max { $0.weight < $1.weight } ?? items[0]
            return DayTile(icon: main.icon, tint: main.tint, bright: main.kind == .due, count: items.count,
                           summary: items.map { $0.debt.person + ", " + $0.title }.joined(separator: ", "))
        }, selected: $selected)
    }
}

/// One event under the calendar.
struct DebtEventRow: View {
    let event: DebtEvent
    let book: Book

    private var amount: String {
        let currency = book.currency(of: event.debt.accountID)
        return switch event.kind {
        case .opened: Money.format(event.debt.amount, currency)
        case .due, .settled: Money.format(book.remaining(event.debt), currency)
        case .repaid(let record): Money.format(record.amount, book.currency(of: record.accountID))
        }
    }

    var body: some View {
        EventRow(icon: event.icon, tint: event.tint, name: event.debt.person, detail: "\(event.title) · \(event.date.shortDate)",
                 isOverdue: event.isOverdue, amount: amount)
    }
}

/// A day to pay back in the list of the nearest ones: how long is left instead of the date.
struct DebtDueRow: View {
    let event: DebtEvent
    let book: Book

    private var left: String {
        let days = event.daysLeft()
        return switch days {
        case ..<0: tr("Просрочен на \(-days) дней")
        case 0: tr("Сегодня")
        case 1: tr("Завтра")
        default: tr("Через \(days) дней")
        }
    }

    var body: some View {
        EventRow(icon: event.icon, tint: event.tint, name: event.debt.person, detail: left, isOverdue: event.isOverdue,
                 amount: Money.format(book.remaining(event.debt), book.currency(of: event.debt.accountID)))
            .contentShape(Rectangle())
    }
}

/// A line of a calendar's list: what, when and how much.
struct EventRow: View {
    let icon: String
    let tint: Color
    let name: String
    let detail: String
    let isOverdue: Bool
    let amount: String

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: icon, tint: tint, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.rowTitle).lineLimit(1)
                Text(detail).font(.rowDetail).foregroundStyle(isOverdue ? Palette.expense : Palette.note)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer()
            Text(amount).fontWeight(.semibold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}
