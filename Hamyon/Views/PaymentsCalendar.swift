import SwiftUI

/// A month of planned payments, Monday first: a day with a payment is a coloured tile with the icon of its category.
/// A tap shows that day's payments.
struct PaymentsCalendar: View {
    @Binding var month: Period
    let occurrences: [PlannedOccurrence]
    let book: Book
    @Binding var selected: Date?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        let calendar = AppCalendar.current
        let range = month.range
        let firstWeekday = (calendar.component(.weekday, from: range.start) + 5) % 7 // Monday is 0
        let byDay = Dictionary(grouping: occurrences) { $0.date.startOfDay }
        VStack(spacing: 12) {
            header
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(MonthCalendar.weekdays, id: \.self) { Text($0).font(.app(.caption).weight(.semibold)).foregroundStyle(Palette.note) }
                // Blanks get negative ids, so they never clash with the days in the same grid.
                ForEach(-firstWeekday..<0, id: \.self) { _ in Color.clear.frame(height: Self.tile) }
                ForEach(0..<range.days, id: \.self) { offset in
                    let day = calendar.date(byAdding: .day, value: offset, to: range.start) ?? range.start
                    if let items = byDay[day] {
                        Button { selected = selected == day ? nil : day } label: { paymentTile(items, day: day) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(accessibility(day: day, items: items))
                            .accessibilityAddTraits(selected == day ? .isSelected : [])
                    } else {
                        emptyTile(number: offset + 1, isToday: calendar.isDateInToday(day))
                    }
                }
            }
            if selected != nil {
                Button("Показать весь месяц") { selected = nil }
                    .font(.app(.footnote).weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent)
            }
        }
        .padding(.vertical, 4)
    }

    private static let tile: CGFloat = 46
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 13, style: .continuous) }

    private var header: some View {
        HStack(spacing: 8) {
            Text(month.title).headingFont().lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if !month.isCurrent() {
                Button("Сегодня") { show(Period(mode: .month)) }
                    .font(.app(.footnote).weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent)
            }
            CircleIconButton(icon: "chevron.left", label: tr("Предыдущий период")) { show(month.shifted(by: -1)) }
            CircleIconButton(icon: "chevron.right", label: tr("Следующий период")) { show(month.shifted(by: 1)) }
        }
    }

    private func show(_ period: Period) {
        month = period
        selected = nil
    }

    private func emptyTile(number: Int, isToday: Bool) -> some View {
        Text("\(number)")
            .font(.app(.callout).weight(isToday ? .bold : .medium))
            .foregroundStyle(isToday ? Palette.accent : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .frame(maxWidth: .infinity, minHeight: Self.tile)
            .background(Color.primary.opacity(0.05), in: shape)
            .overlay { if isToday { shape.strokeBorder(Palette.accent.opacity(0.6)) } }
    }

    /// Bright while the payment waits, pale once it is recorded or skipped.
    private func paymentTile(_ items: [PlannedOccurrence], day: Date) -> some View {
        // What still waits is more important than what is done.
        let main = items.first { $0.state == .waiting } ?? items[0]
        let waits = main.state == .waiting
        let category = book.category(main.payment.categoryID)
        let tint = main.state == .skipped ? Palette.note : category.map { AppColors.color($0.color) } ?? Palette.balance
        let icon = main.payment.type == .transfer ? "arrow.left.arrow.right" : (category?.icon ?? "calendar.badge.clock")
        return Image(systemName: icon)
            .font(.app(size: 18, weight: .semibold))
            .foregroundStyle(waits ? .white : tint)
            .frame(maxWidth: .infinity, minHeight: Self.tile)
            .background(waits ? tint : tint.opacity(0.16), in: shape)
            .overlay(alignment: .topTrailing) {
                if items.count > 1 {
                    Text("\(items.count)")
                        .font(.app(size: 11, weight: .bold))
                        .foregroundStyle(waits ? .white : tint)
                        .padding(.top, 3)
                        .padding(.trailing, 6)
                }
            }
            .overlay {
                if selected == day {
                    shape.strokeBorder(Color.primary, lineWidth: 2)
                } else if AppCalendar.current.isDateInToday(day) {
                    shape.strokeBorder(Palette.accent, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
    }

    private func accessibility(day: Date, items: [PlannedOccurrence]) -> String {
        let payments = items.map { item in
            switch item.state {
            case .waiting: item.payment.name
            case .recorded: item.payment.name + ", " + tr("Записано")
            case .skipped: item.payment.name + ", " + tr("Пропущено")
            }
        }
        return ([day.dayTitle] + payments).joined(separator: ", ")
    }
}
