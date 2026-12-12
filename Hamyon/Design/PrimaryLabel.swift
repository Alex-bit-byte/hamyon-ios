import SwiftUI

/// The face of the main button of a screen: the accent in a soft gradient, as on Android.
struct PrimaryLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.app(size: 17, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(LinearGradient(colors: [Palette.accentStrong, Palette.accentStrong.mix(with: Palette.accent, by: 0.55)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
