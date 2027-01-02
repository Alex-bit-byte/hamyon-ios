import SwiftUI

extension LoanEvent {
    var title: String {
        switch kind {
        case .started: tr("Кредит получен")
        case .payment(let row, _): row.isPaid ? tr("Записано") : tr("Платёж")
        case .extra: tr("Досрочный платёж")
        }
    }

    var icon: String {
        switch kind {
        case .started: "arrow.down.backward"
        case .payment: "percent"
        case .extra: "bolt.fill"
        }
    }

    var waits: Bool {
        if case .payment(let row, _) = kind { !row.isPaid } else { false }
    }

    var isOverdue: Bool { waits && date < Date.now.startOfDay }

    var tint: Color { isOverdue ? Palette.expense : AppColors.color(loan.color) }
}

/// A month of loans: bright tiles are payments to come, pale ones are what is paid.
struct LoansCalendar: View {
    @Binding var month: Period
    let events: [LoanEvent]
    @Binding var selected: Date?

    var body: some View {
        TileCalendar(month: $month, tiles: Dictionary(grouping: events) { $0.date.startOfDay }.mapValues { items in
            let main = items.first(where: \.waits) ?? items[0]
            return DayTile(icon: main.icon, tint: main.tint, bright: main.waits, count: items.count,
                           summary: items.map { $0.loan.name + ", " + $0.title }.joined(separator: ", "))
        }, selected: $selected)
    }
}

struct LoanEventRow: View {
    let event: LoanEvent
    let book: Book

    var body: some View {
        EventRow(icon: event.icon, tint: event.tint, name: event.loan.name, detail: "\(event.title) · \(event.date.shortDate)",
                 isOverdue: event.isOverdue, amount: Money.format(event.amount, book.currency(of: event.loan.accountID)))
    }
}
