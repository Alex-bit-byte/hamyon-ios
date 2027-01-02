import SwiftUI

/// What a day of `TileCalendar` shows instead of its number.
struct DayTile {
    let icon: String
    let tint: Color
    /// Filled while something waits on this day, pale when it is over.
    let bright: Bool
    /// More than one thing on the day: their number stands in the corner.
    var count = 1
    /// What happens on the day, for VoiceOver.
    let summary: String
}

/// A month, Monday first, with coloured tiles on the days when something happens. A tap on a tile chooses its day.
struct TileCalendar: View {
    @Binding var month: Period
    /// By the start of the day.
    let tiles: [Date: DayTile]
    @Binding var selected: Date?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    private static let height: CGFloat = 46
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 13, style: .continuous) }

    var body: some View {
        let calendar = AppCalendar.current
        let range = month.range
        let firstWeekday = (calendar.component(.weekday, from: range.start) + 5) % 7 // Monday is 0
        VStack(spacing: 12) {
            // Turning the page lets the chosen day go; a month set from outside may come with its day.
            MonthHeader(month: Binding(get: { month }, set: { month = $0; selected = nil }))
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(MonthCalendar.weekdays, id: \.self) { Text($0).font(.app(.caption).weight(.semibold)).foregroundStyle(Palette.note) }
                // Blanks get negative ids, so they never clash with the days in the same grid.
                ForEach(-firstWeekday..<0, id: \.self) { _ in Color.clear.frame(height: Self.height) }
                ForEach(0..<range.days, id: \.self) { offset in
                    let day = calendar.date(byAdding: .day, value: offset, to: range.start) ?? range.start
                    if let tile = tiles[day] {
                        Button { selected = selected == day ? nil : day } label: { filled(tile, day: day) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(day.dayTitle + ", " + tile.summary)
                            .accessibilityAddTraits(selected == day ? .isSelected : [])
                    } else {
                        empty(number: offset + 1, isToday: calendar.isDateInToday(day))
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

    private func empty(number: Int, isToday: Bool) -> some View {
        Text("\(number)")
            .font(.app(.callout).weight(isToday ? .bold : .medium))
            .foregroundStyle(isToday ? Palette.accent : .primary)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(Color.primary.opacity(0.05), in: shape)
            .overlay { if isToday { shape.strokeBorder(Palette.accent.opacity(0.6)) } }
    }

    private func filled(_ tile: DayTile, day: Date) -> some View {
        Image(systemName: tile.icon)
            .font(.app(size: 18, weight: .semibold))
            .foregroundStyle(tile.bright ? .white : tile.tint)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(tile.bright ? tile.tint : tile.tint.opacity(0.16), in: shape)
            .overlay(alignment: .topTrailing) {
                if tile.count > 1 {
                    Text("\(tile.count)")
                        .font(.app(size: 11, weight: .bold))
                        .foregroundStyle(tile.bright ? .white : tile.tint)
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
}

/// Switches a list and its calendar, in the header.
struct CalendarButton: View {
    @Binding var shown: Bool

    var body: some View {
        Button { shown.toggle() } label: {
            Label(shown ? "Списком" : "Календарь", systemImage: shown ? "list.bullet" : "calendar")
        }
    }
}
