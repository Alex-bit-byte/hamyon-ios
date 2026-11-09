import SwiftUI

/// Opening animation that continues the launch screen: the arrow spins once, then flies off in
/// the direction it points while the green background dissolves to reveal the main screen.
/// Geometry matches the launch image (a 168 pt picture whose tile is inset by 9.8%), so there is
/// no jump when it takes over.
struct SplashView: View {
    let onReveal: () -> Void
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = 0.0
    @State private var flying = false
    @State private var backgroundFaded = false
    @State private var tileShrunk = false
    @State private var arrowGone = false

    private let tile: CGFloat = 168 * (1 - 2 * 0.098)
    /// Seconds for the arrow's full turn.
    private let spinDuration = 0.28
    /// Seconds for the tile to shrink away.
    private let shrinkDuration = 0.16

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // The green background simply dissolves to reveal the main screen.
                Color("LaunchBackground")
                    .opacity(backgroundFaded ? 0 : 1)

                // The tile with the coin shrinks away while the arrow flies out of it.
                iconBase
                    .scaleEffect(tileShrunk ? 0.001 : 1)

                // The arrow lives on its own layer so it can fly on over the revealed screen.
                RisingArrow()
                    .stroke(
                        Color(red: 0x3F / 255, green: 0x7A / 255, blue: 0x57 / 255),
                        style: StrokeStyle(lineWidth: coinRadius * 0.2, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: coinRadius * 2, height: coinRadius * 2)
                    .rotationEffect(.degrees(spin))
                    .scaleEffect(flying ? 1.7 : 1)
                    .blur(radius: flying ? 2.5 : 0) // a little speed blur
                    // Fly along the way the arrow points: up and to the right at 45 degrees.
                    .offset(
                        x: flying ? max(geo.size.width, geo.size.height) * 1.5 : 0,
                        y: flying ? -(max(geo.size.width, geo.size.height) * 1.5) : 0
                    )
                    .opacity(arrowGone ? 0 : 1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .task { await run() }
    }

    private var coinRadius: CGFloat { tile * 0.33 }

    private var iconBase: some View {
        let r = coinRadius
        return ZStack {
            RoundedRectangle(cornerRadius: tile * 0.2237, style: .continuous)
                .fill(LinearGradient(
                    stops: [
                        .init(color: hex(0xB4D8BF), location: 0),
                        .init(color: hex(0x6FA382), location: 0.5),
                        .init(color: hex(0x3E7355), location: 1),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay {
                    RadialGradient(
                        colors: [.white.opacity(0.35), .clear],
                        center: UnitPoint(x: 0.25, y: 0.15),
                        startRadius: 0,
                        endRadius: tile * 0.75
                    )
                    .clipShape(RoundedRectangle(cornerRadius: tile * 0.2237, style: .continuous))
                }
                .frame(width: tile, height: tile)
                .shadow(color: .black.opacity(0.35), radius: 168 * 0.02, y: 168 * 0.012)

            Circle()
                .fill(LinearGradient(colors: [.white, hex(0xE3EEE7)], startPoint: .top, endPoint: .bottom))
                .frame(width: r * 2, height: r * 2)
                .shadow(color: hex(0x1F4A33).opacity(0.5), radius: tile * 0.045, y: tile * 0.016)
            Circle()
                .stroke(hex(0xC4DBCB), lineWidth: tile * 0.014)
                .frame(width: r * 1.68, height: r * 1.68)
        }
    }

    private func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    private func run() async {
        if reduceMotion {
            onReveal()
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeOut(duration: 0.3)) { backgroundFaded = true; arrowGone = true; tileShrunk = true }
            try? await Task.sleep(for: .milliseconds(350))
            onFinish()
            return
        }
        try? await Task.sleep(for: .milliseconds(280))
        withAnimation(.easeInOut(duration: spinDuration)) { spin = 360 }
        try? await Task.sleep(for: .seconds(spinDuration))
        withAnimation(.easeIn(duration: 0.48)) { flying = true }
        withAnimation(.easeOut(duration: 0.4).delay(0.08)) { backgroundFaded = true }
        withAnimation(.easeIn(duration: shrinkDuration)) { tileShrunk = true }
        // The main screen starts to enter as the background sweeps away.
        try? await Task.sleep(for: .milliseconds(240))
        onReveal()
        try? await Task.sleep(for: .milliseconds(280))
        onFinish()
    }
}

/// The arrow of the icon: a diagonal shaft with a corner head, pointing up and to the right.
private struct RisingArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.width / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let tail = CGPoint(x: c.x - r * 0.4, y: c.y + r * 0.4)
        let tip = CGPoint(x: c.x + r * 0.4, y: c.y - r * 0.4)
        let arm = r * 0.5
        var path = Path()
        path.move(to: tail)
        path.addLine(to: tip)
        path.move(to: CGPoint(x: tip.x - arm, y: tip.y))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: tip.x, y: tip.y + arm))
        return path
    }
}
