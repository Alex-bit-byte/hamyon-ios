import SwiftUI

/// The Hamyon wallet as a flat drawing in one colour: two cards behind a wallet with a clasp.
/// Parts are separated by thin gaps, not by other colours, so it takes any tint.
struct HamyonMark: View {
    var color: Color = Palette.accent

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let scale = side / 100
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * scale, y: origin.y + y * scale) }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: origin.x + x * scale, y: origin.y + y * scale, width: w * scale, height: h * scale)
            }
            func card(_ points: [(CGFloat, CGFloat)]) -> Path {
                var path = Path()
                path.move(to: p(points[0].0, points[0].1))
                for point in points.dropFirst() { path.addLine(to: p(point.0, point.1)) }
                path.closeSubpath()
                return path
            }
            let gap = 2.0 * scale
            let fill = GraphicsContext.Shading.color(color)
            let round = StrokeStyle(lineWidth: 5 * scale, lineJoin: .round)

            func cut(_ path: Path, rounded: Bool = false) {
                var eraser = context
                eraser.blendMode = .destinationOut
                eraser.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: gap * 2 + (rounded ? 5 * scale : 0), lineJoin: .round))
            }
            func paint(_ path: Path, rounded: Bool = false) {
                context.fill(path, with: fill)
                if rounded { context.stroke(path, with: fill, style: round) }
            }

            // The card at the back, then the one in front of it.
            let back = card([(10.5, 34), (10.5, 28), (18, 18.5), (66, 2.5), (77, 8), (77, 34)])
            paint(back, rounded: true)
            let middle = card([(19, 34), (19, 28.5), (23, 26), (75, 13), (83, 17), (83, 34)])
            cut(middle, rounded: true)
            paint(middle, rounded: true)

            // The wallet, with a bite out of its right side.
            let body = UnevenRoundedRectangle(topLeadingRadius: 14 * scale, bottomLeadingRadius: 19 * scale,
                                              bottomTrailingRadius: 19 * scale, topTrailingRadius: 12 * scale)
                .path(in: rect(4, 25, 94.5, 74))
            cut(body)
            paint(body)
            var bite = Path()
            bite.addEllipse(in: rect(81.5 - 0.5, 36.5, 38, 38))
            var eraser = context
            eraser.blendMode = .destinationOut
            eraser.fill(bite, with: .color(.black))

            // The clasp with its snap.
            let flap = UnevenRoundedRectangle(topLeadingRadius: 3 * scale, bottomLeadingRadius: 3 * scale,
                                              bottomTrailingRadius: 11.5 * scale, topTrailingRadius: 11.5 * scale)
                .path(in: rect(0, 48, 44, 23))
            cut(flap)
            paint(flap)
            var hole = Path()
            hole.addEllipse(in: rect(24.6, 52, 14, 14))
            eraser.fill(hole, with: .color(.black))
            var snap = Path()
            snap.addEllipse(in: rect(28.6, 56, 6, 6))
            context.fill(snap, with: fill)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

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
