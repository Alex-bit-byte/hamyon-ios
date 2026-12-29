import SwiftUI

/// Between the welcome pages and the offer: the app's icon and name come up alone on the screen, «Плюс» joins
/// the name, and both fly to the header of the offer. It tells that the tour is over and something else begins.
struct PlusBridge: View {
    enum Stage: Int { case empty, logo, plus, landing }

    let stage: Stage
    /// The icon and the title of the offer, in the space of the welcome screen.
    let icon: CGRect?
    let title: CGRect?
    @State private var nameSize = CGSize.zero
    @State private var titleSize = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let iconSize: CGFloat = 124
    private static let titleFont = Font.app(size: 42, weight: .bold)

    private func reached(_ other: Stage) -> Bool { stage.rawValue >= other.rawValue }

    var body: some View {
        GeometryReader { screen in
            let center = CGPoint(x: screen.size.width / 2, y: screen.size.height * 0.42)
            let landed = stage == .landing && !reduceMotion
            ZStack {
                glow.position(center)
                if !reduceMotion {
                    ForEach(0..<3, id: \.self) { ring($0).position(center) }
                }
                BrandIcon(size: Self.iconSize)
                    .scaleEffect(iconScale(landed: landed))
                    .opacity(reached(.logo) ? 1 : 0)
                    .modifier(Flight(from: center, to: icon?.middle, lag: 0, progress: landed ? 1 : 0))
                name(landed: landed, room: screen.size.width - 48)
                    .modifier(Flight(from: CGPoint(x: center.x, y: center.y + 118), to: title?.middle, lag: 0.35, progress: landed ? 1 : 0))
            }
        }
        .accessibilityHidden(true)
    }

    private func iconScale(landed: Bool) -> CGFloat {
        if landed, let icon { return icon.width / Self.iconSize }
        return reached(.logo) || reduceMotion ? 1 : 0.55
    }

    /// One text from start to end, so it lands exactly on the title: at first only «Hamyon» is uncovered, in the middle.
    private func name(landed: Bool, room: CGFloat) -> some View {
        let fit = titleSize.width > 0 ? min(1, room / titleSize.width) : 1
        let whole = reached(.plus)
        return PlusTitle(font: Self.titleFont, wave: whole && !reduceMotion ? 1 : 0)
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { titleSize = $0 }
            .background {
                Text("Hamyon").font(Self.titleFont).fixedSize().hidden()
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { nameSize = $0 }
            }
            .mask(alignment: .leading) {
                // Room around for the letters raised by the wave.
                Rectangle()
                    .frame(width: (whole ? titleSize.width + 12 : nameSize.width + 3) + 12)
                    .padding(.vertical, -20)
                    .offset(x: -12)
            }
            .offset(x: whole ? 0 : (titleSize.width - nameSize.width) / 2)
            .scaleEffect(landed ? title.map { $0.width / max(1, titleSize.width) } ?? fit : fit)
            .opacity(reached(.logo) ? 1 : 0)
            .offset(y: reached(.logo) || reduceMotion ? 0 : 26)
    }

    private var glow: some View {
        Circle()
            .fill(RadialGradient(colors: [AppColors.color(6).opacity(0.34), AppColors.color(3).opacity(0.14), .clear],
                                 center: .center, startRadius: 10, endRadius: 230))
            .frame(width: 460, height: 460)
            .scaleEffect(stage == .plus ? 1.25 : 0.8)
            .opacity(stage == .logo || stage == .plus ? 1 : 0)
    }

    private struct Ripple { var scale = 1.0, light = 0.0 }

    /// Runs out from under the icon when «Плюс» joins the name.
    private func ring(_ index: Int) -> some View {
        let wait = 0.01 + 0.14 * Double(index)
        return RoundedRectangle(cornerRadius: Self.iconSize * 0.225, style: .continuous)
            .strokeBorder(Palette.accent, lineWidth: 1.5)
            .frame(width: Self.iconSize, height: Self.iconSize)
            .keyframeAnimator(initialValue: Ripple(), trigger: stage == .plus) { view, value in
                view.scaleEffect(value.scale).opacity(stage == .landing ? 0 : value.light)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    LinearKeyframe(1, duration: wait)
                    CubicKeyframe(2.7, duration: 1.0)
                }
                KeyframeTrack(\.light) {
                    LinearKeyframe(0, duration: wait)
                    LinearKeyframe(0.55, duration: 0.08)
                    LinearKeyframe(0, duration: 0.92)
                }
            }
    }
}

/// Sideways first, then up: the name clears the icon before it rises beside it.
/// Both ways are counted from one progress, as separate animations of the offsets run together.
private struct Flight: ViewModifier, Animatable {
    let from: CGPoint
    let to: CGPoint?
    /// The part of the flight after which the way up begins.
    let lag: Double
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private func eased(_ start: Double, _ end: Double) -> Double {
        let t = min(1, max(0, (progress - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }

    func body(content: Content) -> some View {
        let end = to ?? from
        content.position(x: from.x + (end.x - from.x) * eased(0, 0.6), y: from.y + (end.y - from.y) * eased(lag, lag + 0.65))
    }
}

private extension CGRect {
    var middle: CGPoint { CGPoint(x: midX, y: midY) }
}
