import SwiftUI

/// Opening animation that continues the launch screen (a plain green screen, no picture): the white
/// wallet appears, swells a little and fades while the background dissolves to reveal the main screen.
struct SplashView: View {
    let onReveal: () -> Void
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var backgroundFaded = false
    @State private var markGone = false
    @State private var markShown = false

    /// Width of the mark, in points.
    private let markSize: CGFloat = 110

    var body: some View {
        ZStack {
            // The green background simply dissolves to reveal the main screen.
            Color("LaunchBackground")
                .opacity(backgroundFaded ? 0 : 1)
            HamyonMark(color: .white)
                .frame(width: markSize, height: markSize)
                .scaleEffect(markGone ? 1.35 : 1)
                .blur(radius: markGone ? 3 : 0)
                .opacity(markGone ? 0 : (markShown ? 1 : 0))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task { await run() }
    }

    private func run() async {
        withAnimation(.easeOut(duration: 0.25)) { markShown = true }
        if reduceMotion {
            onReveal()
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeOut(duration: 0.3)) { backgroundFaded = true; markGone = true }
            try? await Task.sleep(for: .milliseconds(350))
            onFinish()
            return
        }
        try? await Task.sleep(for: .milliseconds(650))
        withAnimation(.easeIn(duration: 0.45)) { markGone = true }
        withAnimation(.easeOut(duration: 0.4).delay(0.08)) { backgroundFaded = true }
        // The main screen starts to enter as the background sweeps away.
        try? await Task.sleep(for: .milliseconds(240))
        onReveal()
        try? await Task.sleep(for: .milliseconds(280))
        onFinish()
    }
}
