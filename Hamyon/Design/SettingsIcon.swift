import SwiftUI

/// The sign of a row in the settings: white on a bright rounded square, as in the settings of the iPhone.
/// Coloured circles are left to categories and accounts.
struct SettingsIcon: View {
    let name: String
    let color: Color
    @ScaledMetric private var side: CGFloat = 30

    var body: some View {
        Image(systemName: name)
            .font(.system(size: side * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(LinearGradient(colors: [color.mix(with: .white, by: 0.16), color], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Brighter than `AppColors`: those mark the user's own categories, accounts and labels.
enum PlateColor {
    static let yellow = Color(light: 0xFFB800, dark: 0xFFB800)
    static let amber = Color(light: 0xFF9F0A, dark: 0xFF9F0A)
    static let orange = Color(light: 0xFF7A2F, dark: 0xFF7A2F)
    static let red = Color(light: 0xFF453A, dark: 0xFF453A)
    static let pink = Color(light: 0xFF375F, dark: 0xFF375F)
    static let purple = Color(light: 0xBF5AF2, dark: 0xBF5AF2)
    static let violet = Color(light: 0x7D6BFF, dark: 0x7D6BFF)
    static let indigo = Color(light: 0x5E7BFF, dark: 0x5E7BFF)
    static let blue = Color(light: 0x0A84FF, dark: 0x0A84FF)
    static let sky = Color(light: 0x32ADE6, dark: 0x32ADE6)
    static let teal = Color(light: 0x00B8A9, dark: 0x00B8A9)
    static let green = Color(light: 0x30C759, dark: 0x30C759)
    static let grey = Color(light: 0x8E8E93, dark: 0x8E8E93)
}
