import SwiftUI

/// The colour schemes the interface can take: the accent and the tint of the background and cards.
enum ThemeColor: String, CaseIterable, Identifiable {
    case green, blue, purple, pink, orange, teal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .green: "Зелёный"
        case .blue: "Синий"
        case .purple: "Фиолетовый"
        case .pink: "Розовый"
        case .orange: "Оранжевый"
        case .teal: "Бирюзовый"
        }
    }

    var accent: Color {
        switch self {
        case .green: Color(light: 0x6E9C7B, dark: 0x8DBB9B)
        case .blue: Color(light: 0x5B84B8, dark: 0x8DB1E0)
        case .purple: Color(light: 0x8068B0, dark: 0xB09CDC)
        case .pink: Color(light: 0xC06A8C, dark: 0xE49DBB)
        case .orange: Color(light: 0xC58A4A, dark: 0xE6B073)
        case .teal: Color(light: 0x4A9A9A, dark: 0x7CCBC9)
        }
    }

    var top: Color {
        switch self {
        case .green: Color(light: 0xEEF3EF, dark: 0x141916)
        case .blue: Color(light: 0xEEF2F7, dark: 0x131820)
        case .purple: Color(light: 0xF1EFF7, dark: 0x161420)
        case .pink: Color(light: 0xF7EFF2, dark: 0x1E1418)
        case .orange: Color(light: 0xF7F2EC, dark: 0x1C1713)
        case .teal: Color(light: 0xECF4F4, dark: 0x111A1B)
        }
    }

    var bottom: Color {
        switch self {
        case .green: Color(light: 0xE3EAE5, dark: 0x1B221E)
        case .blue: Color(light: 0xE3E9F1, dark: 0x1A212B)
        case .purple: Color(light: 0xE8E4F1, dark: 0x1D1A29)
        case .pink: Color(light: 0xF1E4E9, dark: 0x281A20)
        case .orange: Color(light: 0xF1E9DF, dark: 0x261F19)
        case .teal: Color(light: 0xE0EBEB, dark: 0x172526)
        }
    }

    var card: Color {
        switch self {
        case .green: Color(light: 0xFAFBFA, dark: 0x232B27)
        case .blue: Color(light: 0xFAFBFD, dark: 0x222A36)
        case .purple: Color(light: 0xFBFAFD, dark: 0x2A2536)
        case .pink: Color(light: 0xFDFAFB, dark: 0x36232B)
        case .orange: Color(light: 0xFDFBF8, dark: 0x332B22)
        case .teal: Color(light: 0xF9FCFC, dark: 0x1F2D2E)
        }
    }

    var stroke: Color {
        switch self {
        case .green: Color(light: 0xD5DED8, dark: 0x34413A)
        case .blue: Color(light: 0xD5DDE8, dark: 0x34404F)
        case .purple: Color(light: 0xDDD8E8, dark: 0x3F3852)
        case .pink: Color(light: 0xE8D5DC, dark: 0x4F343E)
        case .orange: Color(light: 0xE8DDD0, dark: 0x4D4132)
        case .teal: Color(light: 0xD0E1E1, dark: 0x304546)
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Как в системе"
        case .light: "Светлый"
        case .dark: "Тёмный"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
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

    private init() {
        let defaults = UserDefaults.standard
        color = defaults.string(forKey: "HamyonThemeColor").flatMap(ThemeColor.init(rawValue:)) ?? .green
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

    var body: some View {
        @Bindable var theme = theme
        Form {
            Section("Цвет") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                    ForEach(ThemeColor.allCases) { option in
                        Button { theme.color = option } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(option.accent)
                                    .frame(width: 44, height: 44)
                                    .overlay {
                                        if theme.color == option {
                                            Image(systemName: "checkmark").font(.headline.weight(.bold)).foregroundStyle(.white)
                                        }
                                    }
                                    .overlay { Circle().strokeBorder(.primary.opacity(theme.color == option ? 0.6 : 0.15), lineWidth: 2) }
                                Text(option.title).font(.footnote)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.title)
                        .accessibilityAddTraits(theme.color == option ? .isSelected : [])
                    }
                }
                .padding(.vertical, 6)
            }
            Section("Режим") {
                Picker("Режим", selection: $theme.appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
    }
}

extension View {
    /// Applies the chosen light or dark mode. Sheets are separate presentations and do not always
    /// inherit the window's choice, so each one applies it itself.
    func appAppearance() -> some View {
        preferredColorScheme(AppTheme.shared.appearance.scheme)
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
