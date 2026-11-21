import SwiftUI

/// The colour schemes the interface can take: the accent and the tint of the background and cards.
enum ThemeColor: String, CaseIterable, Identifiable {
    case teal, green, blue, purple, pink, orange, red, yellow

    var id: String { rawValue }

    var title: String {
        switch self {
        case .green: "Зелёный"
        case .blue: "Синий"
        case .purple: "Фиолетовый"
        case .pink: "Розовый"
        case .orange: "Оранжевый"
        case .teal: "Бирюзовый"
        case .red: "Красный"
        case .yellow: "Жёлтый"
        }
    }

    var accent: Color {
        switch self {
        case .green: Color(light: 0x609B71, dark: 0x8DBB9B)
        case .blue: Color(light: 0x447BC0, dark: 0x8DB1E0)
        case .purple: Color(light: 0x7454B4, dark: 0xB09CDC)
        case .pink: Color(light: 0xC75481, dark: 0xE49DBB)
        case .orange: Color(light: 0xCC8334, dark: 0xE6B073)
        case .teal: Color(light: 0x3C9999, dark: 0x7CCBC9)
        case .red: Color(light: 0xC0443E, dark: 0xE8908A)
        case .yellow: Color(light: 0x9C7C1C, dark: 0xE8C85A)
        }
    }

    /// For filled buttons with white text: the colour darkened enough to read on.
    var strong: Color {
        switch self {
        case .green: Color(light: 0x3F6B4B, dark: 0x3F6B4B)
        case .blue: Color(light: 0x2F5C99, dark: 0x2F5C99)
        case .purple: Color(light: 0x5A3F94, dark: 0x5A3F94)
        case .pink: Color(light: 0xA33D66, dark: 0xA33D66)
        case .orange: Color(light: 0xA8651F, dark: 0xA8651F)
        case .teal: Color(light: 0x1F7A7A, dark: 0x1F7A7A)
        case .red: Color(light: 0x9E3430, dark: 0x9E3430)
        case .yellow: Color(light: 0x7A6010, dark: 0x7A6010)
        }
    }

    var top: Color {
        switch self {
        case .green: Color(light: 0xE1F3E5, dark: 0x141916)
        case .blue: Color(light: 0xE3EBF6, dark: 0x131820)
        case .purple: Color(light: 0xE8E3F6, dark: 0x161420)
        case .pink: Color(light: 0xF6E3EA, dark: 0x1E1418)
        case .orange: Color(light: 0xF5ECE1, dark: 0x1C1713)
        case .teal: Color(light: 0xDFF4F4, dark: 0x111A1B)
        case .red: Color(light: 0xF6E3E3, dark: 0x1E1414)
        case .yellow: Color(light: 0xF4F0DE, dark: 0x1C1A11)
        }
    }

    var bottom: Color {
        switch self {
        case .green: Color(light: 0xD0E8D7, dark: 0x1B221E)
        case .blue: Color(light: 0xD0DEEF, dark: 0x1A212B)
        case .purple: Color(light: 0xDAD1F0, dark: 0x1D1A29)
        case .pink: Color(light: 0xF0D1DD, dark: 0x281A20)
        case .orange: Color(light: 0xEEE0CD, dark: 0x261F19)
        case .teal: Color(light: 0xC9EDED, dark: 0x172526)
        case .red: Color(light: 0xEFD2CF, dark: 0x281A19)
        case .yellow: Color(light: 0xEDE5C8, dark: 0x262216)
        }
    }

    var card: Color {
        switch self {
        case .green: Color(light: 0xF6F9F6, dark: 0x232B27)
        case .blue: Color(light: 0xF6F8FB, dark: 0x222A36)
        case .purple: Color(light: 0xF8F6FB, dark: 0x2A2536)
        case .pink: Color(light: 0xFBF6F8, dark: 0x36232B)
        case .orange: Color(light: 0xFAF8F5, dark: 0x332B22)
        case .teal: Color(light: 0xF5FAFA, dark: 0x1F2D2E)
        case .red: Color(light: 0xFBF6F6, dark: 0x362524)
        case .yellow: Color(light: 0xFAF9F4, dark: 0x332E1F)
        }
    }

    /// The cards and their outline on the black theme: nearly black with a trace of the accent.
    var blackCard: Color { Color(white: 0.09).mix(with: accent, by: 0.04) }
    var blackStroke: Color { Color(white: 0.2).mix(with: accent, by: 0.06) }

    var stroke: Color {
        switch self {
        case .green: Color(light: 0xCADACF, dark: 0x34413A)
        case .blue: Color(light: 0xC7D4E7, dark: 0x34404F)
        case .purple: Color(light: 0xD3C9E7, dark: 0x3F3852)
        case .pink: Color(light: 0xE7C7D3, dark: 0x4F343E)
        case .orange: Color(light: 0xE5D6C3, dark: 0x4D4132)
        case .teal: Color(light: 0xC2E0E0, dark: 0x304546)
        case .red: Color(light: 0xE7C8C6, dark: 0x4F3736)
        case .yellow: Color(light: 0xE3DBBE, dark: 0x4D4630)
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    /// Dark with true black behind everything and near-black cards (saves power on OLED screens).
    case black

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Система"
        case .light: "Светлый"
        case .dark: "Тёмный"
        case .black: "Чёрный"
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
                .font(.title3.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.16), in: Circle())
            Text(title).font(.title3.weight(.semibold))
            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(.secondary)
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
            Section("Цвет") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                    ForEach(ThemeColor.allCases) { option in
                        Button {
                            if Entitlements.shared.allows(color: option) { theme.color = option } else { paywall = .theme }
                        } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(option.accent)
                                    .frame(width: 44, height: 44)
                                    .overlay {
                                        if !Entitlements.shared.allows(color: option) {
                                            Image(systemName: "lock.fill").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                        } else if theme.shownColor == option {
                                            Image(systemName: "checkmark").font(.headline.weight(.bold)).foregroundStyle(.white)
                                        }
                                    }
                                    .overlay { Circle().strokeBorder(.primary.opacity(theme.shownColor == option ? 0.6 : 0.15), lineWidth: 2) }
                                Text(option.title).font(.footnote)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.title)
                        .accessibilityAddTraits(theme.shownColor == option ? .isSelected : [])
                    }
                }
                .padding(.vertical, 6)
            }
            Section("Режим") {
                Picker("Режим", selection: Binding(
                    get: { theme.appearance },
                    set: { new in
                        if Entitlements.shared.allows(appearance: new) { theme.appearance = new } else { paywall = .theme }
                    }
                )) {
                    ForEach(AppearanceMode.allCases) { mode in
                        if Entitlements.shared.allows(appearance: mode) { Text(mode.title).tag(mode) } else { Text("\(mode.title) 🔒").tag(mode) }
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .paywall($paywall)
    }
}

extension View {
    /// Applies the chosen light or dark mode. Sheets are separate presentations and do not always
    /// inherit the window's choice, so each one applies it itself.
    func appAppearance() -> some View {
        preferredColorScheme(AppTheme.shared.shownAppearance.scheme)
            .environment(\.locale, Locale(identifier: "ru_RU"))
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
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct BackCircleButton: View {
    let action: () -> Void
    var body: some View { CircleIconButton(icon: "chevron.left", label: "Назад", action: action) }
}

struct CloseCircleButton: View {
    let action: () -> Void
    var body: some View { CircleIconButton(icon: "xmark", label: "Закрыть", action: action) }
}
