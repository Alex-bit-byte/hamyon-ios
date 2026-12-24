import SwiftUI

/// The two modes as cards, on the first launch and in Settings.
struct ModeCards: View {
    @Binding var selection: AppMode

    var body: some View {
        VStack(spacing: 12) {
            ForEach(AppMode.allCases) { mode in
                let on = mode == selection
                Button { selection = mode } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            IconBadge(icon: mode.icon, tint: mode == .simple ? Palette.accent : Palette.chart, size: 36)
                            Text(mode.title).font(.app(size: 20, weight: .bold))
                            Spacer(minLength: 0)
                            if on { Image(systemName: "checkmark").font(.app(size: 18, weight: .bold)).foregroundStyle(Palette.accent) }
                        }
                        Text(mode.purpose).font(.app(.headline))
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(mode.points, id: \.self) { Text($0) }
                        }
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.note)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(on ? Palette.accent.opacity(0.16) : Color.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(on ? Palette.accent : Color.cardStroke, lineWidth: on ? 2 : 1) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("mode.\(mode.rawValue)")
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// Settings → «Режим»: the mode, and for the simple one the sections to bring back.
struct ModeSettings: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var settings = AppSettings.shared
        let hidden = store.book.runningSections.filter { !settings.shows($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ModeCards(selection: $settings.mode)
                if !hidden.isEmpty {
                    Label {
                        Text("Скрыто, но продолжает работать: \(hidden.map { $0.title.lowercased() }.joined(separator: ", ")). Записи и напоминания оттуда приходят как раньше.")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.loan)
                    }
                    .font(.app(.subheadline))
                    .padding(.horizontal, 4)
                }
                if settings.isSimple {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Добавить разделы").headingFont()
                        ForEach(PlanningSection.allCases, id: \.self) { section in
                            Toggle(section.title, isOn: Binding(
                                get: { settings.simpleSections.contains(section.rawValue) },
                                set: { on in
                                    settings.simpleSections.removeAll { $0 == section.rawValue }
                                    if on { settings.simpleSections.append(section.rawValue) }
                                }))
                        }
                    }
                    .card()
                }
                Text(settings.isSimple ? "Включённые разделы появятся во вкладке «Планы». Режим меняет только вид, данные остаются на месте."
                                       : "Режим меняет только вид, данные остаются на месте.")
                    .font(.app(.footnote)).foregroundStyle(Palette.note).padding(.horizontal, 4)
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .animation(.default, value: settings.mode)
        }
        .background { AppBackground() }
        .navigationTitle("Режим")
        .inlineTitle()
    }
}

/// Home of the simple mode: what was spent this month and on what.
struct MonthSpendingCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    private static let months = ["январе", "феврале", "марте", "апреле", "мае", "июне", "июле", "августе", "сентябре", "октябре", "ноябре", "декабре"]

    private struct Part: Identifiable {
        let id: Int
        let name: String
        let amount: Minor
        let share: Double
        let color: Color
    }

    var body: some View {
        let book = store.book
        let range = Period(mode: .month).range
        let parts = parts(of: book.structure(.expense, in: range))
        Button { router.openStatistics(.spending) } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Потрачено в \(Self.months[AppCalendar.current.component(.month, from: .now) - 1])").headingFont()
                    Spacer()
                    Text(Money.format(book.total(.expense, in: range), book.baseCurrency))
                        .font(.app(.headline)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
                if parts.isEmpty {
                    Text("Трат пока нет").font(.app(.subheadline)).foregroundStyle(Palette.note)
                } else {
                    GeometryReader { area in
                        let width = area.size.width - CGFloat(parts.count - 1) * 3
                        HStack(spacing: 3) {
                            ForEach(parts) { part in
                                part.color.frame(width: max(2, width * part.share))
                            }
                        }
                    }
                    .frame(height: 12)
                    .clipShape(Capsule())
                    .accessibilityHidden(true)
                    ForEach(parts) { part in
                        HStack(spacing: 8) {
                            Circle().fill(part.color).frame(width: 9, height: 9)
                            Text(part.name).lineLimit(1)
                            Spacer()
                            Text(Money.format(part.amount, book.baseCurrency)).monospacedDigit().foregroundStyle(Palette.note)
                        }
                        .font(.app(.subheadline))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// The three largest categories and everything else together.
    private func parts(of shares: [CategoryShare]) -> [Part] {
        var result = shares.prefix(3).enumerated().map { index, share in
            Part(id: index, name: share.category?.name ?? "Без категории", amount: share.amount, share: share.share,
                 color: share.category.map { AppColors.color($0.color) } ?? .gray)
        }
        let rest = shares.dropFirst(3)
        if !rest.isEmpty {
            result.append(Part(id: 3, name: "Остальное", amount: rest.reduce(Minor(0)) { $0 + $1.amount },
                               share: rest.reduce(0) { $0 + $1.share }, color: .gray))
        }
        return result
    }
}
