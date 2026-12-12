import SwiftUI

/// Where the opening icon goes: a first-run screen marks its own icon, and the splash flies there.
@MainActor @Observable
final class SplashTarget {
    static let shared = SplashTarget()
    /// The splash is up, so the screen's own icon stays hidden.
    var covering = false
    /// The marked icon, in the window.
    var frame: CGRect?
}

private struct SplashDestination: ViewModifier {
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { SplashTarget.shared.frame = $0 }
            .onDisappear { SplashTarget.shared.frame = nil }
            .opacity(SplashTarget.shared.covering ? 0 : 1)
    }
}

extension View {
    func splashDestination() -> some View { modifier(SplashDestination()) }
}

/// Opening animation that continues the launch screen (a plain light or dark screen, no picture): the app
/// icon appears, swells a little and fades while the background dissolves to reveal the main screen.
struct SplashView: View {
    let onReveal: () -> Void
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var backgroundFaded = false
    @State private var markGone = false
    @State private var markShown = false
    /// Set when there is an icon on the screen below to fly to.
    @State private var landing: CGRect?

    /// Width of the mark, in points.
    private let markSize: CGFloat = 132

    var body: some View {
        GeometryReader { screen in
        ZStack {
            // The same colour as the app background, light or dark, so nothing flashes between launch and the app.
            Color("LaunchBackdrop")
                .opacity(backgroundFaded ? 0 : 1)
            BrandIcon(size: markSize, shadow: false)
                .scaleEffect(landing.map { $0.width / markSize } ?? (markGone ? 1.35 : 1))
                .blur(radius: markGone ? 3 : 0)
                .opacity(markGone ? 0 : (markShown ? 1 : 0))
                .position(landing.map { CGPoint(x: $0.midX, y: $0.midY) }
                          ?? CGPoint(x: screen.size.width / 2, y: screen.size.height / 2))
        }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { SplashTarget.shared.covering = true }
        .onDisappear { SplashTarget.shared.covering = false }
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
        if let target = SplashTarget.shared.frame {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { landing = target }
            withAnimation(.easeOut(duration: 0.4)) { backgroundFaded = true }
            onReveal()
            try? await Task.sleep(for: .milliseconds(600))
            onFinish()
            return
        }
        withAnimation(.easeIn(duration: 0.26)) { markGone = true }
        withAnimation(.easeOut(duration: 0.25).delay(0.04)) { backgroundFaded = true }
        // The main screen starts to enter as the background sweeps away.
        try? await Task.sleep(for: .milliseconds(130))
        onReveal()
        try? await Task.sleep(for: .milliseconds(170))
        onFinish()
    }
}
