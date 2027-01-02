import SwiftUI

/// The colour schemes the interface can take: the accent and the tint of the background and cards.
enum ThemeColor: String, CaseIterable, Identifiable {
    case teal, green, blue, purple, pink, orange, red, yellow, white

    var id: String { rawValue }

    var title: String {
        switch self {
        case .green: tr("Зелёный")
        case .blue: tr("Синий")
        case .purple: tr("Фиолетовый")
        case .pink: tr("Розовый")
        case .orange: tr("Оранжевый")
        case .teal: tr("Бирюзовый")
        case .red: tr("Красный")
        case .yellow: tr("Жёлтый")
        case .white: tr("Белый")
        }
    }

    var accent: Color {
        switch self {
        case .green: Color(light: 0x2E9E6B, dark: 0x5DD39E)
        case .blue: Color(light: 0x3B7DD8, dark: 0x6EA8FF)
        case .purple: Color(light: 0x7C5CD6, dark: 0xA78BFA)
        case .pink: Color(light: 0xD4588A, dark: 0xF472B6)
        case .orange: Color(light: 0xD9701F, dark: 0xFDA45C)
        case .teal: Color(light: 0x0F9D96, dark: 0x2DD4BF)
        case .red: Color(light: 0xD64A3A, dark: 0xF87171)
        case .yellow: Color(light: 0x956300, dark: 0xF2BC4B)
        case .white: Color(light: 0x3A4452, dark: 0xAEB8C6)
        }
    }

    /// For filled buttons with white text: the colour saturated enough to read on.
    var strongHex: UInt32 {
        switch self {
        case .green: 0x278255
        case .blue: 0x2F6BC4
        case .purple: 0x6A4BC4
        case .pink: 0xB83F72
        case .orange: 0xB85F14
        case .teal: 0x0C857F
        case .red: 0xB83B2C
        case .yellow: 0x956300
        case .white: 0x4A5563
        }
    }

    var strong: Color { Color(light: strongHex, dark: strongHex) }

    /// The big coloured panel behind the total: from deep to bright, across.
    /// Each shade is picked by hand: a colour mixed with black turns muddy, the warm ones most of all.
    var hero: [Color] {
        // The white theme's panel is one of the cards: white by day, their dark shade at night.
        if self == .white { return Array(repeating: Color.cardBackground, count: 3) }
        let hex: [UInt32] = switch self {
        case .teal: [0x06544F, 0x0C857F, 0x1FA399]
        case .green: [0x0F5A39, 0x1F8556, 0x35A56F]
        case .blue: [0x1B3C82, 0x2F6BC4, 0x4A8BDD]
        case .purple: [0x3D2788, 0x6A4BC4, 0x8766DC]
        case .pink: [0x82204D, 0xB83F72, 0xD6608F]
        case .orange: [0x9A3D08, 0xC65F14, 0xE07F2C]
        case .red: [0x7D1D16, 0xB83B2C, 0xD65645]
        case .yellow: [0x8C5200, 0xB87500, 0xD69A14]
        case .white: []
        }
        return hex.map { Color(light: $0, dark: $0) }
    }

    /// Text and icons on the hero: white on a coloured panel, the usual ink on the white one.
    var heroInk: Color { self == .white ? .primary : .white }

    /// The month's line on the home screen: the theme's colour, blue on the white theme.
    var trend: Color { self == .white ? Palette.chart : accent }

    /// The filled choice of a segmented control, with white text on it.
    var segment: [Color] {
        self == .white ? [strong, Color(light: 0x667282, dark: 0x667282)] : [hero[1], hero[2]]
    }

    // The screens are one neutral ground whatever the colour; the colour lives in accents and the hero.
    var top: Color { Color(light: 0xF4F6F3, dark: 0x0C1117) }
    var bottom: Color { top }
    var card: Color { Color(light: 0xFFFFFF, dark: 0x171F29) }

    /// The cards and their outline on the black theme.
    var blackCard: Color { Color(light: 0x121213, dark: 0x121213) }
    var blackStroke: Color { Color(light: 0x1E201F, dark: 0x1E201F) }

    var stroke: Color { Color(light: 0xEBEEF2, dark: 0x232D3A) }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    /// Dark with true black behind everything and near-black cards (saves power on OLED screens).
    case black

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: tr("Система")
        case .light: tr("Светлый")
        case .dark: tr("Тёмный")
        case .black: tr("Чёрный")
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark, .black: .dark
        }
    }
}

/// The chosen colour scheme and light/dark mode, kept on the device.
@Observable
final class AppTheme {
    static let shared = AppTheme()

    var color: ThemeColor {
        didSet { UserDefaults.standard.set(color.rawValue, forKey: "HamyonThemeColor") }
    }
    var appearance: AppearanceMode {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "HamyonAppearance") }
    }

    /// What is drawn: the choice, unless it needs the subscription and it is off (the choice is kept for when it is back).
    var shownColor: ThemeColor { Entitlements.shared.allows(color: color) ? color : Entitlements.freeColor }
    var shownAppearance: AppearanceMode { Entitlements.shared.allows(appearance: appearance) ? appearance : .dark }

    /// Back to what a fresh install has: teal, light or dark as the system is.
    func reset() {
        color = .teal
        appearance = .system
    }

    private init() {
        let defaults = UserDefaults.standard
        color = defaults.string(forKey: "HamyonThemeColor").flatMap(ThemeColor.init(rawValue:)) ?? .teal
        appearance = defaults.string(forKey: "HamyonAppearance").flatMap(AppearanceMode.init(rawValue:)) ?? .system
    }
}

/// One settings button: a card with an icon, the title and a line about the current choice.
struct SettingsTile: View {
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.app(.title3).weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.16), in: Circle())
            Text(title).font(.app(.title3).weight(.semibold))
            Text(subtitle)
                .font(.app(.footnote))
                .foregroundStyle(Palette.note)
                .lineLimit(2)
        }
        // One fixed size for every tile, however long the line under the title is.
        .frame(maxWidth: .infinity, minHeight: 124, maxHeight: 124, alignment: .topLeading)
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The colour choices and the light/dark mode.
struct ThemeForm: View {
    private let theme = AppTheme.shared
    @State private var paywall: PlusFeature?

    var body: some View {
        @Bindable var theme = theme
        Form {
            ListSection(tr("Режим")) {
                SegmentedChoice(tr("Режим"), selection: Binding(
                    get: { theme.appearance },
                    set: { new in
                        if Entitlements.shared.allows(appearance: new) { theme.appearance = new } else { paywall = .theme }
                    }
                ), options: AppearanceMode.allCases.map { ($0, $0.title) }, locked: { !Entitlements.shared.allows(appearance: $0) })
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            ListSection(tr("Цвет")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 210), spacing: 12)], spacing: 14) {
                    ForEach(ThemeColor.allCases) { option in
                        let allowed = Entitlements.shared.allows(color: option)
                        let chosen = theme.shownColor == option
                        Button {
                            if allowed { theme.color = option } else { paywall = .theme }
                        } label: {
                            VStack(spacing: 7) {
                                ThemePreview(option: option)
                                    .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(chosen ? option.accent : Color.cardStroke, lineWidth: chosen ? 3 : 1) }
                                HStack(spacing: 5) {
                                    if !allowed { Image(systemName: "lock.fill").foregroundStyle(Palette.note) }
                                    if chosen { Image(systemName: "checkmark.circle.fill").foregroundStyle(option.accent) }
                                    Text(option.title)
                                }
                                .font(.app(.footnote).weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(allowed ? option.title : tr("\(option.title), нужна подписка"))
                        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(.vertical, 6)
                // On the row, not the section: there they moved the heading too.
                .listRowInsets(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
                .listRowBackground(Color.clear)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .paywall($paywall)
    }
}

/// The home screen in small, drawn in one theme's colours with made-up sums in dollars.
private struct ThemePreview: View {
    let option: ThemeColor

    var body: some View {
        VStack(spacing: 6) {
            header
            chart
            HStack(spacing: 5) {
                account("banknote.fill", tr("Наличные"), 32_000)
                account("creditcard.fill", tr("Карта"), 216_050)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
        }
        .background(Color.screenTop)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        // A picture, not text to read: it keeps its size whatever the text size is.
        .dynamicTypeSize(.large)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Ср, 23 дек.").font(.app(size: 9, weight: .semibold))
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "eye")
                    Image(systemName: "bell")
                    Image(systemName: "gear")
                }
                .font(.system(size: 8, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(option.heroInk.opacity(0.16), in: Capsule())
            }
            Text("Общий баланс").font(.app(size: 8)).opacity(0.8)
            Text(Money.format(248_050, "USD"))
                .font(.app(size: 20, weight: .bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(option.heroInk)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: option.hero, startPoint: .leading, endPoint: .trailing),
            in: UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous))
    }

    private var chart: some View {
        GeometryReader { area in
            Path { path in
                let points: [(CGFloat, CGFloat)] = [(0, 0.8), (0.18, 0.62), (0.4, 0.7), (0.58, 0.55), (0.72, 0.12), (0.84, 0.4), (1, 0.3)]
                for (i, point) in points.enumerated() {
                    let spot = CGPoint(x: point.0 * area.size.width, y: point.1 * area.size.height)
                    if i == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
                }
            }
            .stroke(option.trend, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 26)
        .padding(.horizontal, 10)
    }

    private func account(_ icon: String, _ name: String, _ amount: Minor) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                Image(systemName: icon).foregroundStyle(option.accent)
                Text(name).foregroundStyle(Palette.note)
            }
            .font(.app(size: 8, weight: .semibold))
            .lineLimit(1)
            Text(Money.format(amount, "USD"))
                .font(.app(size: 10, weight: .bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

extension View {
    /// Applies the chosen light or dark mode. Sheets are separate presentations and do not always
    /// inherit the window's choice, so each one applies it itself.
    func appAppearance() -> some View {
        preferredColorScheme(AppTheme.shared.shownAppearance.scheme)
            .environment(\.locale, Language.shared.locale)
    }
}

/// A round icon button, the same look as the system back button on the iPhone, for the panels on the Mac.
struct CircleIconButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.app(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
