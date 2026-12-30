import SwiftUI

/// The face of the main button of a screen: the accent in a soft gradient, as on Android.
struct PrimaryLabel: View {
    let title: String
    /// A smaller line under the title.
    var note: String?

    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.app(size: 17, weight: .bold))
            if let note { Text(note).font(.app(size: 13, weight: .medium)) }
        }
            .multilineTextAlignment(.center)
            .padding(.vertical, note == nil ? 0 : 9)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(LinearGradient(colors: [Palette.accentStrong, Palette.accentStrong.mix(with: Palette.accent, by: 0.55)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
