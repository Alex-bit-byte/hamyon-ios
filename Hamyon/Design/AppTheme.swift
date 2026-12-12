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
        case .green: Color(light: 0x2E9E6B, dark: 0x5DD39E)
        case .blue: Color(light: 0x3B7DD8, dark: 0x6EA8FF)
        case .purple: Color(light: 0x7C5CD6, dark: 0xA78BFA)
        case .pink: Color(light: 0xD4588A, dark: 0xF472B6)
        case .orange: Color(light: 0xD9701F, dark: 0xFDA45C)
        case .teal: Color(light: 0x0F9D96, dark: 0x2DD4BF)
        case .red: Color(light: 0xD64A3A, dark: 0xF87171)
        case .yellow: Color(light: 0x9C7C1C, dark: 0xFACC15)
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
        case .yellow: 0x7F6410
        }
    }

    var strong: Color { Color(light: strongHex, dark: strongHex) }

    /// The big coloured panel behind the total: from deep to bright, across.
    var hero: [Color] {
        [strong.mix(with: .black, by: 0.35), strong, strong.mix(with: .white, by: 0.12)]
    }

    // The screens are one neutral ground whatever the colour; the colour lives in accents and the hero.
    var top: Color { Color(light: 0xF4F6F3, dark: 0x0C1117) }
    var bottom: Color { top }
    var card: Color { Color(light: 0xFFFFFF, dark: 0x171F29) }

    /// The cards and their outline on the black theme.
    var blackCard: Color { Color(light: 0x14171C, dark: 0x14171C) }
    var blackStroke: Color { Color(light: 0x232D3A, dark: 0x232D3A) }

    var stroke: Color { Color(light: 0xEBEEF2, dark: 0x232D3A) }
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
                .font(.app(.title3).weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.16), in: Circle())
            Text(title).font(.app(.title3).weight(.semibold))
            Text(subtitle)
                .font(.app(.footnote))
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
                                            Image(systemName: "lock.fill").font(.app(.subheadline).weight(.bold)).foregroundStyle(.white)
                                        } else if theme.shownColor == option {
                                            Image(systemName: "checkmark").font(.app(.headline).weight(.bold)).foregroundStyle(.white)
                                        }
                                    }
                                    .overlay { Circle().strokeBorder(.primary.opacity(theme.shownColor == option ? 0.6 : 0.15), lineWidth: 2) }
                                Text(option.title).font(.app(.footnote))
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

struct BackCircleButton: View {
    let action: () -> Void
    var body: some View { CircleIconButton(icon: "chevron.left", label: "Назад", action: action) }
}

struct CloseCircleButton: View {
    let action: () -> Void
    var body: some View { CircleIconButton(icon: "xmark", label: "Закрыть", action: action) }
}
