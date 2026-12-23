import SwiftUI

/// What the subscription opens, as tiles of different sizes (the same set as on Android).
/// Shared by the subscription screen and the welcome pages.
struct PlusBento: View {
    var body: some View {
        VStack(spacing: 8) {
            pair {
                tile(LinearGradient(colors: [Palette.accentStrong, Palette.accent], startPoint: .topLeading, endPoint: .bottomTrailing)) {
                    Text("∞").font(.app(size: 48, weight: .bold)).frame(height: 48).accessibilityHidden(true)
                    title("Любое число счетов")
                }
                .foregroundStyle(.white)
                tile {
                    Text("300 МБ").font(.app(size: 34, weight: .bold)).foregroundStyle(Palette.accent).accessibilityHidden(true)
                    title("300 МБ для фото")
                }
            }
            pair {
                tile {
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach([0.4, 0.62, 0.48, 0.75, 0.55, 0.88, 0.66, 1.0], id: \.self) { value in
                            RoundedRectangle(cornerRadius: 4).fill(Palette.accent).frame(height: 40 * value)
                        }
                    }
                    .frame(height: 40, alignment: .bottom)
                    .accessibilityHidden(true)
                    title("Графики и обзор года")
                }
                tile {
                    HStack(spacing: 5) {
                        ForEach([0, 2, 3, 7, 1, 6], id: \.self) { Circle().fill(AppColors.color($0)).frame(width: 15, height: 15) }
                        Circle().fill(.black).frame(width: 15, height: 15)
                    }
                    .frame(height: 40)
                    .accessibilityHidden(true)
                    title("Все цвета и чёрный режим")
                }
            }
            HStack(spacing: 14) {
                Image(systemName: "wand.and.stars").font(.app(size: 28, weight: .semibold)).accessibilityHidden(true)
                Text("Бюджет по вашим тратам").font(.app(size: 17, weight: .bold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(LinearGradient(colors: [Color(light: 0x4F46A8, dark: 0x4F46A8), Color(light: 0x8B6CE0, dark: 0x8B6CE0),
                                                Color(light: 0xC45FA0, dark: 0xC45FA0)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    IconBadge(icon: "gauge.with.dots.needle.33percent", tint: Palette.accent, size: 40)
                    Spacer()
                    IconBadge(icon: "calendar.badge.clock", tint: AppColors.color(9), size: 40)
                    Spacer()
                    IconBadge(icon: "flag.fill", tint: AppColors.color(2), size: 40)
                    Spacer()
                    IconBadge(icon: "person.2.fill", tint: AppColors.color(4), size: 40)
                    Spacer()
                    IconBadge(icon: "percent", tint: AppColors.color(5), size: 40)
                }
                .accessibilityHidden(true)
                title("Больше бюджетов, платежей, целей, долгов и кредитов")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            pair {
                small("square.grid.2x2.fill", "Выбор подкатегорий в записях")
                small("magnifyingglass", "Поиск по сумме")
                small("tablecells", "Выгрузка в CSV")
            }
        }
    }

    /// Tiles of one row share the height of the tallest.
    private func pair(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 8) { content() }.fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ fill: LinearGradient? = nil, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(14)
            .background(fill.map(AnyShapeStyle.init) ?? AnyShapeStyle(Color.cardBackground),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func small(_ icon: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.app(size: 22, weight: .semibold)).foregroundStyle(Palette.accent).accessibilityHidden(true)
            Text(text).font(.app(size: 12, weight: .semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 74, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(11)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.app(size: 14, weight: .bold)).fixedSize(horizontal: false, vertical: true)
    }
}
