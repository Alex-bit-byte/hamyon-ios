import SwiftUI

/// The app icon as a picture (light and dark versions from the asset catalog), rounded like an app icon.
struct BrandIcon: View {
    var size: CGFloat
    var shadow = true

    var body: some View {
        Image("BrandIcon")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .shadow(color: .black.opacity(shadow ? 0.18 : 0), radius: size * 0.08, y: size * 0.04)
            .accessibilityHidden(true)
    }
}
