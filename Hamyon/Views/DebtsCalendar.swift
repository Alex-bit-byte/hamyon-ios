import SwiftUI

extension DebtEvent {
    var title: String {
        switch kind {
        case .opened: debt.direction.verb
        case .due: tr("Срок возврата")
        case .repaid: tr("Возврат")
        }
    }

    var icon: String {
        if case .repaid = kind { "arrow.uturn.backward" } else { debt.direction == .lent ? "arrow.up.forward" : "arrow.down.backward" }
    }

    var isOverdue: Bool { kind == .due && date < Date.now.startOfDay }

    var tint: Color {
        if isOverdue { return Palette.expense }
        if case .repaid = kind { return Palette.income }
        return debt.direction == .lent ? Palette.loan : Palette.balance
    }
}

/// A month of debts: bright tiles are the days to pay back, pale ones are when money was lent, borrowed or returned.
struct DebtsCalendar: View {
    @Binding var month: Period
    let events: [DebtEvent]
    @Binding var selected: Date?

    var body: some View {
        TileCalendar(month: $month, tiles: Dictionary(grouping: events) { $0.date.startOfDay }.mapValues { items in
            let main = items.first { $0.kind == .due } ?? items[0]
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
        case .due: Money.format(book.remaining(event.debt), currency)
        case .repaid(let record): Money.format(record.amount, book.currency(of: record.accountID))
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(icon: event.icon, tint: event.tint, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.debt.person).font(.rowTitle).lineLimit(1)
                Text("\(event.date.dayTitle) · \(event.title)")
                    .font(.rowDetail)
                    .foregroundStyle(event.isOverdue ? Palette.expense : Palette.note)
            }
            Spacer()
            Text(amount).fontWeight(.semibold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}
