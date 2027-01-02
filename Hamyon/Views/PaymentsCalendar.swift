import SwiftUI

/// A month of planned payments: a day with a payment is a tile in the colour and with the icon of its category.
struct PaymentsCalendar: View {
    @Binding var month: Period
    let occurrences: [PlannedOccurrence]
    let book: Book
    @Binding var selected: Date?

    var body: some View {
        TileCalendar(month: $month, tiles: Dictionary(grouping: occurrences) { $0.date.startOfDay }.mapValues(tile), selected: $selected)
    }

    private func tile(_ items: [PlannedOccurrence]) -> DayTile {
        // What still waits is more important than what is done.
        let main = items.first { $0.state == .waiting } ?? items[0]
        let category = book.category(main.payment.categoryID)
        return DayTile(icon: main.payment.type == .transfer ? "arrow.left.arrow.right" : (category?.icon ?? "calendar.badge.clock"),
                       tint: main.state == .skipped ? Palette.note : category.map { AppColors.color($0.color) } ?? Palette.balance,
                       bright: main.state == .waiting, count: items.count, summary: items.map(summary).joined(separator: ", "))
    }

    private func summary(_ item: PlannedOccurrence) -> String {
        switch item.state {
        case .waiting: item.payment.name
        case .recorded: item.payment.name + ", " + tr("Записано")
        case .skipped: item.payment.name + ", " + tr("Пропущено")
        }
    }
}
