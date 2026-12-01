import SwiftUI

/// Opening animation that continues the launch screen (a plain light or dark screen, no picture): the app
/// icon appears, swells a little and fades while the background dissolves to reveal the main screen.
struct SplashView: View {
    let onReveal: () -> Void
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var backgroundFaded = false
    @State private var markGone = false
    @State private var markShown = false

    /// Width of the mark, in points.
    private let markSize: CGFloat = 132

    var body: some View {
        ZStack {
            // The same colour as the app background, light or dark, so nothing flashes between launch and the app.
            Color("LaunchBackdrop")
                .opacity(backgroundFaded ? 0 : 1)
            BrandIcon(size: markSize, shadow: false)
                .scaleEffect(markGone ? 1.35 : 1)
                .blur(radius: markGone ? 3 : 0)
                .opacity(markGone ? 0 : (markShown ? 1 : 0))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task { await run() }
    }

    private func run() async {
        withAnimation(.easeOut(duration: 0.15)) { markShown = true }
        if reduceMotion {
            onReveal()
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.3)) { backgroundFaded = true; markGone = true }
            try? await Task.sleep(for: .milliseconds(350))
            onFinish()
            return
        }
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(.easeIn(duration: 0.26)) { markGone = true }
        withAnimation(.easeOut(duration: 0.25).delay(0.04)) { backgroundFaded = true }
        // The main screen starts to enter as the background sweeps away.
        try? await Task.sleep(for: .milliseconds(130))
        onReveal()
        try? await Task.sleep(for: .milliseconds(170))
        onFinish()
    }
}
