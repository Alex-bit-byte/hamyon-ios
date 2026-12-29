import SwiftUI

/// What the subscription improves, one thing at a time: a small moving picture and "free → Plus" under it.
/// After the last one all of them stay together as badges. Shared by the subscription screen and the welcome pages.
struct PlusStory: View {
    /// The feature the screen was opened for is shown first.
    var first: PlusFeature?
    /// Takes all the height it is given instead of its usual one.
    var fills = false
    /// Just before the finale: the wave starts at the title above and runs down into the card.
    var onFinale: () -> Void = {}
    @State private var start = Date.now
    /// Set while a finger is held on the card: the story stands still at this moment.
    @State private var pausedAt: Date?
    /// The last touch was long enough to be a hold.
    @State private var held = false
    @State private var finaleShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let length = 3.6
    private static let height: CGFloat = 410

    enum Step: CaseIterable {
        case accounts, plans, charts, smartBudget, theme, photos, records

        init(_ feature: PlusFeature) {
            switch feature {
            case .accounts: self = .accounts
            case .budgets, .payments, .goals, .debts, .loans: self = .plans
            case .charts, .overview: self = .charts
            case .smartBudget: self = .smartBudget
            case .theme: self = .theme
            case .photos: self = .photos
            case .subcategories, .amountSearch, .csv: self = .records
            }
        }

        /// The light of the backdrop, and the colour of the words on the white capsule.
        var colors: [Color] {
            switch self {
            case .accounts: [AppColors.color(6), AppColors.color(2)]
            case .plans: [AppColors.color(3), AppColors.color(7)]
            case .charts: [AppColors.color(2), AppColors.color(3)]
            case .smartBudget: [AppColors.color(7), AppColors.color(1)]
            case .theme: [AppColors.color(6), AppColors.color(3)]
            case .photos: [AppColors.color(1), AppColors.color(5)]
            case .records: [AppColors.color(0), AppColors.color(6)]
            }
        }

        /// One word and one picture for the finale.
        var word: String {
            switch self {
            case .accounts: tr("Счета")
            case .plans: tr("Планы")
            case .charts: tr("Графики")
            case .smartBudget: tr("Бюджет")
            case .theme: tr("Цвета")
            case .photos: tr("Фото")
            case .records: tr("Поиск")
            }
        }

        var icon: String {
            switch self {
            case .accounts: "wallet.bifold.fill"
            case .plans: "flag.fill"
            case .charts: "chart.pie.fill"
            case .smartBudget: "wand.and.stars"
            case .theme: "paintpalette.fill"
            case .photos: "photo.fill"
            case .records: "magnifyingglass"
            }
        }

        var tint: Color {
            switch self {
            case .accounts: AppColors.color(6)
            case .plans: AppColors.color(1)
            case .charts: AppColors.color(2)
            case .smartBudget: AppColors.color(7)
            case .theme: AppColors.color(3)
            case .photos: AppColors.color(5)
            case .records: AppColors.color(0)
            }
        }

        var title: String {
            switch self {
            case .accounts: tr("Любое число счетов")
            case .plans: tr("Планы без ограничений")
            case .charts: tr("Графики и обзор года")
            case .smartBudget: tr("Бюджет по вашим тратам")
            case .theme: tr("Все цвета и чёрный режим")
            case .photos: tr("Больше места для фото")
            case .records: tr("Подкатегории, поиск по сумме, CSV")
            }
        }

        var free: String {
            switch self {
            case .accounts: tr("3 счета")
            case .plans: tr("1–3 каждого вида")
            case .charts: tr("этот месяц")
            case .smartBudget: tr("вручную")
            case .theme: tr("1 цвет")
            case .photos: tr("20 МБ")
            case .records: tr("простой поиск")
            }
        }

        var plus: String {
            switch self {
            case .accounts, .plans: tr("сколько угодно")
            case .charts: tr("любой период")
            case .smartBudget: tr("подберём сами")
            case .theme: tr("все цвета")
            case .photos: tr("300 МБ")
            case .records: tr("всё сразу")
            }
        }
    }

    private var steps: [Step] {
        let all = Step.allCases
        guard let first, let place = all.firstIndex(of: Step(first)) else { return all }
        return Array(all[place...] + all[..<place])
    }

    var body: some View {
        GeometryReader { area in story(area.size) }
            .frame(minHeight: Self.height, idealHeight: Self.height, maxHeight: fills ? .infinity : Self.height)
            .dynamicTypeSize(.large)
            .task(id: [start, pausedAt]) {
                guard pausedAt == nil, !finaleShown else { return }
                let before = Double(steps.count) * Self.length - 0.55 - Date.now.timeIntervalSince(start)
                try? await Task.sleep(for: .seconds(max(0, before)))
                guard !Task.isCancelled, !reduceMotion else { return }
                finaleShown = true
                onFinale()
            }
            .onAppear { jump(to: 0) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("Плюс открывает:") + " " + steps.map { tr("\($0.title), бесплатно \($0.free), в Плюсе \($0.plus)") }.joined(separator: "; "))
    }

    private func story(_ size: CGSize) -> some View {
        TimelineView(.animation(paused: reduceMotion || pausedAt != nil)) { context in
            let t = reduceMotion ? .infinity : max(0, (pausedAt ?? context.date).timeIntervalSince(start))
            let place = t.isFinite ? min(steps.count, Int(t / Self.length)) : steps.count
            let local = t.isFinite ? t - Double(place) * Self.length : 10
            VStack(spacing: 12) {
                progress(t)
                if place < steps.count {
                    page(steps[place], local, in: size)
                } else {
                    summary(local, in: size)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .frame(height: size.height, alignment: .top)
            .overlay { if place == steps.count { WaveOfLight(t: local, length: Self.sweep) } }
            .background { backdrop(place, local, clock: t.isFinite ? t : 0) }
            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            // The picture is always light on dark, whatever the theme.
            .environment(\.colorScheme, .dark)
            .contentShape(Rectangle())
            // Held, the story waits; a short tap goes to the next step.
            .onTapGesture {
                // Lifting the finger after a hold is not a tap.
                if !reduceMotion, !held { jump(to: place == steps.count ? 0 : place + 1) }
            }
            // Never completes, only tells of the finger; a drag gesture here would stop the sheet from being pulled down.
            .onLongPressGesture(minimumDuration: .infinity) {} onPressingChanged: { down in
                guard !reduceMotion else { return }
                if down { held = false; pausedAt = .now } else { resume() }
            }
        }
    }

    /// Goes on from where it stopped.
    private func resume() {
        guard let stopped = pausedAt else { return }
        let pause = Date.now.timeIntervalSince(stopped)
        held = pause > 0.3
        start += pause
        pausedAt = nil
    }

    private func jump(to place: Int) {
        pausedAt = nil
        finaleShown = false
        start = .now.addingTimeInterval(-Double(place) * Self.length)
    }

    private func progress(_ t: Double) -> some View {
        HStack(spacing: 5) {
            ForEach(steps.indices, id: \.self) { i in
                let part = min(1, max(0, t / Self.length - Double(i)))
                Capsule().fill(.white.opacity(0.22))
                    .overlay(alignment: .leading) {
                        GeometryReader { area in Capsule().fill(.white).frame(width: area.size.width * part) }
                    }
                    .frame(height: 4)
            }
        }
    }

    /// Slow waves of light in the colours of the step; the next step's colours flow in.
    private func backdrop(_ place: Int, _ t: Double, clock: Double) -> some View {
        func pair(_ i: Int) -> [Color] {
            if i < 0 { return steps[0].colors }
            if i >= steps.count { return [AppColors.color(6), AppColors.color(3)] }
            // The step about colours tries them on the whole card.
            if steps[i] == .theme, i == place { let now = PlusPicture.tried(t).color; return [now, now] }
            return steps[i].colors
        }
        let mix = Motion.ease(t, 0, 0.7)
        let a = pair(place - 1)[0].mix(with: pair(place)[0], by: mix), b = pair(place - 1)[1].mix(with: pair(place)[1], by: mix)
        let deep = a.mix(with: .black, by: 0.62), dark = b.mix(with: .black, by: 0.5)
        let x = Float(0.5 + 0.22 * sin(clock * 0.9)), y = Float(0.42 + 0.16 * cos(clock * 0.7))
        return MeshGradient(width: 3, height: 3,
                            points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [x, y], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                            colors: [deep, dark, deep, dark, a.mix(with: .black, by: 0.08), b.mix(with: .black, by: 0.3), deep, deep, dark])
    }

    private func page(_ step: Step, _ t: Double, in size: CGSize) -> some View {
        // Everything but the picture takes about 164 points.
        let scale = max(0.5, min(size.width / 318, (size.height - 164) / 246))
        let enter = Motion.ease(t, 0, 0.5), leave = Motion.ease(t, Self.length - 0.3, 0.3)
        return VStack(spacing: 14) {
            PlusPicture(step: step, t: t)
                .frame(width: 300, height: 246)
                .scaleEffect(scale * (0.86 + 0.14 * enter + 0.12 * leave))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(step.title)
                .font(.app(size: 21, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .offset(y: 16 * (1 - Motion.ease(t, 0.15, 0.5)))
            HStack(spacing: 10) {
                Text(step.free).foregroundStyle(.white.opacity(0.7))
                    .overlay { Capsule().fill(.white.opacity(0.8)).frame(height: 1.5).scaleEffect(x: Motion.ease(t, 0.9, 0.35), anchor: .leading) }
                Image(systemName: "arrow.right").foregroundStyle(.white.opacity(0.7)).opacity(Motion.ease(t, 1.05, 0.3))
                Text(step.plus)
                    .foregroundStyle(step.colors[0].mix(with: .black, by: 0.45))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(.white, in: Capsule())
                    .shadow(color: .white.opacity(0.45), radius: 12)
                    .popIn(Motion.pop(t, 1.15))
                    .background { Sparks(t: t - 1.2, count: 16, reach: 85).frame(width: 260, height: 200) }
            }
            .font(.app(size: 15, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
        }
        .blur(radius: 9 * (1 - enter) + 9 * leave)
        .opacity(enter * (1 - leave))
    }

    /// Seconds the wave takes from the top of the card to its bottom.
    private static let sweep = 1.3

    /// Everything together: bright badges jump out of the wave and light runs between them.
    private func summary(_ t: Double, in size: CGSize) -> some View {
        let field = CGSize(width: size.width - 36, height: size.height - 36 - 16 - 58)
        let badge = min(92, field.height / 3 - 34, field.width / 3 - 18)
        func shown(_ y: Double) -> Double { Self.sweep * (y + 40) / (size.height + 80) }
        func start(_ i: Int) -> Double { shown(100 + spot(i, in: field).y) + Double(i % 3) * 0.07 }
        return VStack(spacing: 0) {
            Text("Всё в одной подписке")
                .font(.app(size: 23, weight: .bold))
                .frame(height: 58)
                .popIn(0.6 + 0.4 * Motion.pop(t, shown(40)))
                .opacity(Motion.ease(t, shown(40), 0.35))
            ZStack {
                threads(t, in: field, from: Self.sweep + 0.1)
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    let place = spot(i, in: field)
                    let out = Motion.pop(t, start(i), 0.75)
                    // Each in turn lights up once everything is in place.
                    let beat = max(0, sin((t - Self.sweep - 0.9 - Double(i) * 0.28) * 3.2)) * (t > Self.sweep + 0.9 + Double(i) * 0.28 ? 1 : 0)
                    VStack(spacing: 7) {
                        SceneBadge(icon: step.icon, color: step.tint, size: badge)
                            .overlay { Circle().strokeBorder(.white.opacity(0.35 + 0.5 * beat), lineWidth: 1.5) }
                            .shadow(color: step.tint.opacity(0.5 + 0.5 * beat), radius: 10 + 12 * beat)
                            .scaleEffect(1 + 0.07 * beat)
                            .rotationEffect(.degrees(-50 * (1 - min(1, out))))
                            .background { Sparks(t: t - start(i) - 0.1, count: 16, reach: badge * 1.05).frame(width: badge * 3, height: badge * 3) }
                        Text(step.word).font(.app(size: 14, weight: .bold)).fixedSize()
                    }
                    .popIn(out)
                    .position(x: place.x + Motion.sway(t, 3, speed: 1.3, shift: Double(i) * 1.4),
                              y: place.y + Motion.sway(t, 4, speed: 1.6, shift: Double(i) * 0.9) - 34 * (1 - min(1, out)))
                }
            }
            .frame(width: field.width, height: field.height)
        }
        .frame(maxWidth: .infinity)
    }

    /// Two, three and two in a row.
    private func spot(_ i: Int, in field: CGSize) -> CGPoint {
        let row = i < 2 ? 0 : i < 5 ? 1 : 2
        let column = Double(i < 2 ? i : i < 5 ? i - 2 : i - 5) - (row == 1 ? 1 : 0.5)
        return CGPoint(x: field.width / 2 + column * field.width / 3, y: field.height * (Double(row) + 0.5) / 3)
    }

    /// Threads from the middle badge to the others with a spark running along each.
    private func threads(_ t: Double, in field: CGSize, from start: Double) -> some View {
        Canvas { context, _ in
            let middle = spot(3, in: field), drawn = Motion.ease(t, start, 0.8)
            guard drawn > 0 else { return }
            for i in steps.indices where i != 3 {
                let end = spot(i, in: field)
                func along(_ part: Double) -> CGPoint { CGPoint(x: middle.x + (end.x - middle.x) * part, y: middle.y - 12 + (end.y - middle.y) * part) }
                var line = Path()
                line.move(to: along(0))
                line.addLine(to: along(drawn))
                context.stroke(line, with: .color(.white.opacity(0.28)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 7]))
                guard t > start + 0.8 else { continue }
                let run = ((t - start) * 0.55 + Double(i) * 0.17).truncatingRemainder(dividingBy: 1), spark = along(run)
                var glow = context
                glow.opacity = sin(run * .pi)
                glow.addFilter(.shadow(color: .white, radius: 6))
                glow.fill(Path(ellipseIn: CGRect(x: spark.x - 3.5, y: spark.y - 3.5, width: 7, height: 7)), with: .color(.white))
            }
        }
    }
}

/// «Hamyon Плюс»: when `wave` changes, a wave of light runs through its letters.
struct PlusTitle: View {
    let font: Font
    let wave: Int
    @State private var place = 1.0

    var body: some View {
        let text = Text("Hamyon Плюс").font(font)
        text
            .textRenderer(LetterWave(place: place))
            .overlay {
                text.foregroundStyle(LinearGradient(colors: [AppColors.color(6), AppColors.color(2), AppColors.color(3)], startPoint: .leading, endPoint: .trailing))
                    .textRenderer(LetterWave(place: place, lit: true))
                    .accessibilityHidden(true)
            }
            .onChange(of: wave) {
                place = 0
                withAnimation(.linear(duration: 0.95)) { place = 1 }
            }
    }
}

/// Lifts the letters the wave is passing; `lit` draws only those, as bright as they are high.
private struct LetterWave: TextRenderer {
    var place: Double
    var lit = false

    var animatableData: Double {
        get { place }
        set { place = newValue }
    }

    // Room for the raised letters.
    var displayPadding: EdgeInsets { EdgeInsets(top: 14, leading: 8, bottom: 8, trailing: 8) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            let width = max(1, line.typographicBounds.rect.width), left = line.typographicBounds.rect.minX
            for run in line {
                for letter in run {
                    let box = letter.typographicBounds.rect
                    // The crest starts before the first letter and leaves after the last one.
                    let far = ((box.midX - left) / width - (place * 1.7 - 0.35)) / 0.3
                    let high = abs(far) < 1 ? pow(cos(far * .pi / 2), 2) : 0
                    if lit, high <= 0 { continue }
                    var copy = context
                    if lit { copy.opacity = high; copy.addFilter(.shadow(color: AppColors.color(6).opacity(0.7), radius: 7 * high)) }
                    copy.translateBy(x: box.midX, y: box.maxY - 9 * high)
                    copy.scaleBy(x: 1 + 0.14 * high, y: 1 + 0.14 * high)
                    copy.translateBy(x: -box.midX, y: -box.maxY)
                    copy.draw(letter)
                }
            }
        }
    }
}

/// A crest of light rolling down the card once.
private struct WaveOfLight: View {
    let t: Double
    let length: Double

    var body: some View {
        Canvas { context, size in
            guard t < length + 0.3 else { return }
            let front = -40 + (size.height + 80) * t / length
            for (depth, light) in [(150.0, 0.16), (80, 0.24), (26, 0.5)] {
                func edge(_ x: Double) -> Double { front + 15 * sin(x / 58 + t * 5) + 7 * sin(x / 27 - t * 4) }
                var band = Path()
                band.move(to: CGPoint(x: 0, y: edge(0)))
                for x in stride(from: 0, through: size.width + 6, by: 6) { band.addLine(to: CGPoint(x: x, y: edge(x))) }
                band.addLine(to: CGPoint(x: size.width + 6, y: front - depth - 30))
                band.addLine(to: CGPoint(x: 0, y: front - depth - 30))
                band.closeSubpath()
                context.fill(band, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(light)]),
                                                         startPoint: CGPoint(x: 0, y: front - depth), endPoint: CGPoint(x: 0, y: front + 12)))
            }
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
    }
}

/// A burst of light flying apart and falling a little.
private struct Sparks: View {
    let t: Double
    let count: Int
    let reach: Double

    var body: some View {
        Canvas { context, size in
            guard t > 0, t < 1.6 else { return }
            for i in 0..<count {
                // The same spread every time, without a stored random.
                let turn = Double(i) * 2.399963, far = 0.45 + 0.55 * abs(sin(Double(i) * 12.9898))
                let out = Motion.ease(t, 0, 1.1) * reach * far
                let side = (1 - t / 1.6) * (3 + 5 * abs(cos(Double(i) * 4.1)))
                let spot = CGPoint(x: size.width / 2 + cos(turn) * out, y: size.height / 2 + sin(turn) * out * 0.8 + 26 * t * t)
                let color: Color = i % 3 == 0 ? .white : AppColors.color([1, 2, 6, 7, 4][i % 5]).mix(with: .white, by: 0.45)
                context.opacity = 1 - t / 1.6
                context.fill(Path(ellipseIn: CGRect(x: spot.x - side / 2, y: spot.y - side / 2, width: side, height: side)), with: .color(color))
            }
        }
        .allowsHitTesting(false)
    }
}

/// The picture of one improvement, drawn from the seconds since it appeared.
private struct PlusPicture: View {
    let step: PlusStory.Step
    let t: Double

    var body: some View {
        switch step {
        case .accounts: accounts
        case .plans: plans
        case .charts: charts
        case .smartBudget: smartBudget
        case .theme: theme
        case .photos: photos
        case .records: records
        }
    }

    /// Three cards in a hand, then the fan opens wider and wider.
    private var accounts: some View {
        let open = Motion.ease(t, 0.9, 1.1)
        return ZStack {
            halo(230)
            ForEach(0..<7, id: \.self) { i in
                let from = Double(i) - 3
                let first = abs(from) <= 1
                let color = AppColors.color([5, 1, 6, 2, 3, 7, 4][i])
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [color.mix(with: .white, by: 0.35), color, color.mix(with: .black, by: 0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(alignment: .topLeading) {
                        Image(systemName: ["lock.fill", "banknote.fill", "wallet.bifold.fill", "creditcard.fill", "building.columns.fill", "dollarsign", "eurosign"][i])
                            .font(.system(size: 17, weight: .bold)).foregroundStyle(.white).padding(11)
                    }
                    .overlay { shine(0.6 + Double(i) * 0.1) }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.35)) }
                    .frame(width: 96, height: 148)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 5)
                    .rotationEffect(.degrees(from * (first ? 11 + 3 * open : 14 * open) + Motion.sway(t, 1.5, shift: from * 0.4)), anchor: UnitPoint(x: 0.5, y: 1.35))
                    .popIn(first ? Motion.pop(t, 0.1 + Double(i) * 0.07) : Motion.ease(t, 0.85, 0.3))
            }
            .offset(y: 14)
        }
        // The open fan is wider than the picture.
        .scaleEffect(1 - 0.13 * open)
        .rotation3DEffect(.degrees(Motion.sway(t, 9, speed: 1.6)), axis: (x: 0.3, y: 1, z: 0))
    }

    /// Light runs along the sign of infinity, the plans float around it.
    private var plans: some View {
        let items = [("gauge.with.dots.needle.33percent", 0, -112.0, -72.0), ("calendar.badge.clock", 2, 0, -98), ("flag.fill", 1, 112, -72),
                     ("person.2.fill", 4, -62, 90), ("percent", 5, 62, 90)]
        let drawn = Motion.ease(t, 0.5, 1.3)
        let run = (t * 0.45).truncatingRemainder(dividingBy: 1)
        return ZStack {
            halo(250)
            Infinity().trim(from: 0, to: drawn).stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 13, lineCap: .round))
                .shadow(color: .white.opacity(0.8), radius: 16)
                .frame(width: 170, height: 76)
            Infinity().trim(from: run, to: min(1, run + 0.12)).stroke(AppColors.color(7), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .frame(width: 170, height: 76)
                .opacity(Motion.ease(t, 1.7, 0.4))
            ForEach(items.indices, id: \.self) { i in
                let out = Motion.pop(t, 0.15 + Double(i) * 0.12, 0.7)
                SceneBadge(icon: items[i].0, color: AppColors.color(items[i].1), size: 58)
                    .overlay { Circle().strokeBorder(.white.opacity(0.4)) }
                    .popIn(out)
                    .offset(x: items[i].2 * out + Motion.sway(t, 4, shift: Double(i) * 1.7), y: items[i].3 * out + Motion.sway(t, 6, speed: 1.8, shift: Double(i)))
            }
        }
    }

    /// One month, then the year rises and a glowing line runs over it.
    private var charts: some View {
        let values = [0.3, 0.46, 0.38, 0.6, 0.45, 0.72, 0.55, 0.48, 0.7, 0.6, 0.85, 1]
        let drawn = Motion.ease(t, 1.3, 1.3)
        let step = 24.0, high = 170.0
        let line = Path { path in
            for i in values.indices {
                let point = CGPoint(x: step * (Double(i) + 0.5), y: high + 22 - high * values[i] - 16)
                if i == 0 { path.move(to: point) } else {
                    let before = path.currentPoint ?? point, middle = (before.x + point.x) / 2
                    path.addCurve(to: point, control1: CGPoint(x: middle, y: before.y), control2: CGPoint(x: middle, y: point.y))
                }
            }
        }.trimmedPath(from: 0, to: max(0.001, drawn))
        return ZStack(alignment: .bottom) {
            halo(250)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(values.indices, id: \.self) { i in
                    let grown = i == 11 ? Motion.pop(t, 0.15) : Motion.pop(t, 0.7 + Double(10 - i) * 0.06)
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(LinearGradient(colors: [.white.opacity(0.95), AppColors.color([2, 3, 7][i / 4]).mix(with: .white, by: 0.25).opacity(0.55)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 17, height: max(0, high * values[i] * grown))
                        Text(["Я", "Ф", "М", "А", "М", "И", "И", "А", "С", "О", "Н", "Д"][i])
                            .font(.app(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).frame(height: 14)
                    }
                    .frame(width: step)
                }
            }
            .frame(height: 212, alignment: .bottom)
            ZStack(alignment: .topLeading) {
                line.stroke(AppColors.color(1).mix(with: .white, by: 0.3), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .shadow(color: AppColors.color(1), radius: 8)
                if let end = line.currentPoint, drawn > 0.01 {
                    Circle().fill(.white).frame(width: 12, height: 12).shadow(color: .white, radius: 10).position(end)
                }
            }
            .frame(width: step * 12, height: 212)
        }
        .rotation3DEffect(.degrees(Motion.sway(t, 8, speed: 1.3)), axis: (x: 0, y: 1, z: 0))
    }

    /// The wand flies down the rows and leaves a limit on each.
    private var smartBudget: some View {
        let rows = [("cart.fill", 1, 0.72), ("car.fill", 2, 0.5), ("cup.and.saucer.fill", 5, 0.38), ("gift.fill", 3, 0.24)]
        let path = Motion.ease(t, 0.8, 1.7) * 3
        func limit(_ at: Double) -> Double {
            let i = min(2, max(0, Int(at))), part = at - Double(i)
            return 180 * ((rows[i].2 + 0.1) * (1 - part) + (rows[i + 1].2 + 0.1) * part)
        }
        return ZStack {
            halo(250)
            VStack(spacing: 14) {
                ForEach(rows.indices, id: \.self) { i in
                    // When the wand passes this row.
                    let hit = 0.8 + 1.7 * (1 - pow(1 - Double(i) / 3, 1.0 / 3)) * (i == 3 ? 0.75 : 1)
                    HStack(spacing: 14) {
                        SceneBadge(icon: rows[i].0, color: AppColors.color(rows[i].1), size: 42)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.16)).frame(width: 180, height: 18)
                            Capsule().fill(LinearGradient(colors: [AppColors.color(rows[i].1), .white], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(0, 180 * rows[i].2 * Motion.ease(t, 0.2 + Double(i) * 0.08, 0.6)), height: 18)
                            Capsule().fill(.white).frame(width: 5, height: 34).shadow(color: .white, radius: 8)
                                .background { Sparks(t: t - hit, count: 10, reach: 34).frame(width: 90, height: 90) }
                                .popIn(Motion.pop(t, hit))
                                .offset(x: 180 * (rows[i].2 + 0.1))
                        }
                    }
                    .frame(height: 42)
                    .opacity(Motion.ease(t, Double(i) * 0.08, 0.3))
                }
            }
            Image(systemName: "wand.and.stars").font(.system(size: 34, weight: .semibold)).foregroundStyle(.white)
                .shadow(color: .white, radius: 12)
                .rotationEffect(.degrees(Motion.sway(t, 12, speed: 7)))
                .offset(x: -62 + limit(path) + 20, y: -84 + path * 56 - 14)
                .opacity(Motion.ease(t, 0.55, 0.25) * (1 - Motion.ease(t, 2.5, 0.4)))
        }
    }

    private static let colors: [Color] = [6, 2, 3, 7, 1].map { AppColors.color($0) } + [.black]

    /// The colour being tried on and since when.
    static func tried(_ t: Double) -> (place: Int, since: Double, color: Color) {
        let place = min(colors.count - 1, max(0, Int((t - 0.8) / 0.4) + (t < 0.8 ? 0 : 1)))
        let since = place == 0 ? 0 : t - 0.8 - Double(place - 1) * 0.4
        return (place, since, colors[max(0, place - 1)].mix(with: colors[place], by: Motion.ease(since, 0, 0.35)))
    }

    /// A phone turning in the light: each colour floods its screen, black last.
    private var theme: some View {
        let now = Self.tried(t)
        let wave = Motion.ease(now.since, 0, 0.4)
        return ZStack {
            halo(250)
            ForEach(Self.colors.indices, id: \.self) { i in
                let angle = Double(i) / 6 * 2 * .pi + t * 0.5
                let out = Motion.pop(t, 0.2 + Double(i) * 0.07, 0.7)
                Circle().fill(Self.colors[i]).frame(width: i == now.place ? 44 : 32, height: i == now.place ? 44 : 32)
                    .overlay { Circle().strokeBorder(.white.opacity(i == now.place ? 1 : 0.5), lineWidth: i == now.place ? 3 : 1.5) }
                    .shadow(color: Self.colors[i], radius: 9)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: now.place)
                    .popIn(out)
                    .offset(x: cos(angle) * 122 * out, y: sin(angle) * 96 * out)
            }
            ZStack {
                VStack(alignment: .leading, spacing: 11) {
                    Capsule().fill(.white.opacity(0.6)).frame(width: 34, height: 6)
                    Capsule().fill(.white).frame(width: 66, height: 13)
                    ForEach(0..<3, id: \.self) { _ in
                        HStack(spacing: 8) {
                            Circle().fill(.white.opacity(0.9)).frame(width: 20, height: 20)
                            Capsule().fill(.white.opacity(0.45)).frame(height: 8)
                        }
                        .padding(7)
                        .background(.white.opacity(0.17), in: RoundedRectangle(cornerRadius: 11))
                    }
                }
                .padding(12)
            }
            .frame(width: 112, height: 204)
            .background { Circle().fill(Self.colors[now.place]).frame(width: 460 * wave, height: 460 * wave).offset(y: 80) }
            .background(Self.colors[max(0, now.place - 1)])
            .overlay { shine(0.5) }
            .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(.white.opacity(0.85), lineWidth: 3) }
            .shadow(color: .black.opacity(0.4), radius: 16, y: 10)
            .rotation3DEffect(.degrees(Motion.sway(t, 20, speed: 1.9)), axis: (x: 0.15, y: 1, z: 0))
            .popIn(Motion.pop(t, 0, 0.6))
        }
    }

    /// Photos fly in from all sides while the ring of room fills up.
    private var photos: some View {
        let grown = Motion.ease(t, 0.8, 1.5)
        let share = (20 + 280 * grown) / 300
        let shots = [("doc.text.fill", 2, -112.0, -72.0, -12.0), ("fork.knife", 5, 114, -66, 10), ("photo.fill", 6, -116, 58, 9),
                     ("bag.fill", 7, 112, 64, -9)]
        return ZStack {
            halo(250)
            Circle().stroke(.white.opacity(0.16), lineWidth: 16).frame(width: 146, height: 146)
            Circle().trim(from: 0, to: share)
                .stroke(AngularGradient(colors: [AppColors.color(1).mix(with: .white, by: 0.5), .white], center: .center, startAngle: .zero, endAngle: .degrees(360 * share)),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: .white.opacity(0.7), radius: 12)
                .frame(width: 146, height: 146)
            VStack(spacing: -2) {
                Text(Motion.number(20 + 280 * grown)).font(.app(size: 42, weight: .bold).monospacedDigit())
                Text("МБ").font(.app(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
            }
            ForEach(shots.indices, id: \.self) { i in
                let landed = Motion.ease(t, i == 0 ? 0.1 : 0.8 + Double(i) * 0.24, 0.7)
                let color = AppColors.color(shots[i].1)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [color.mix(with: .white, by: 0.45), color], startPoint: .top, endPoint: .bottom))
                    .overlay { Image(systemName: shots[i].0).font(.system(size: 21, weight: .semibold)).foregroundStyle(.white) }
                    .padding(5)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .frame(width: 60, height: 66)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 5)
                    .rotationEffect(.degrees(shots[i].4 + 120 * (1 - landed)))
                    .scaleEffect(1 + 0.9 * (1 - landed))
                    .offset(x: shots[i].2 * (1 + 1.3 * (1 - landed)), y: shots[i].3 * (1 + 1.3 * (1 - landed)) + Motion.sway(t, 4, shift: Double(i) * 1.3))
                    .opacity(min(1, landed * 2))
            }
        }
    }

    /// Three glass plates turn over towards you one after another.
    private var records: some View {
        let rows = [("square.grid.2x2.fill", tr("Продукты › Фрукты"), 0), ("magnifyingglass", tr("от 100 до 500"), 2), ("tablecells", tr("Записи.csv"), 1)]
        return ZStack {
            halo(250)
            VStack(spacing: 14) {
                ForEach(rows.indices, id: \.self) { i in
                    let start = 0.15 + Double(i) * 0.45
                    let turned = Motion.pop(t, start, 0.7)
                    HStack(spacing: 13) {
                        SceneBadge(icon: rows[i].0, color: AppColors.color(rows[i].2), size: 42)
                        Text(rows[i].1).font(.app(size: 16, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 24)).foregroundStyle(.white)
                            .shadow(color: .white.opacity(0.8), radius: 8)
                            .background { Sparks(t: t - start - 0.5, count: 12, reach: 42).frame(width: 110, height: 110) }
                            .popIn(Motion.pop(t, start + 0.45))
                    }
                    .padding(.horizontal, 13)
                    .frame(width: 278, height: 64)
                    .background(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.35)) }
                    .rotation3DEffect(.degrees(80 * (1 - turned)), axis: (x: 1, y: 0, z: 0), anchor: .bottom)
                    .opacity(min(1, turned * 1.5))
                    .offset(x: Motion.sway(t, 5, shift: Double(i) * 1.2))
                }
            }
        }
    }

    /// Soft light behind the picture, breathing.
    private func halo(_ side: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [.white.opacity(0.3), .white.opacity(0)], center: .center, startRadius: 0, endRadius: side / 2))
            .frame(width: side, height: side)
            .scaleEffect(1.05 + Motion.sway(t, 0.08, speed: 2))
    }

    /// A streak of light crossing a surface once.
    private func shine(_ start: Double) -> some View {
        GeometryReader { area in
            LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: area.size.width * 0.5, height: area.size.height * 1.6)
                .rotationEffect(.degrees(22))
                .offset(x: area.size.width * (-1 + 2.6 * Motion.ease(t, start, 1.2)), y: -area.size.height * 0.3)
        }
    }
}

private struct Infinity: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for i in 0...120 {
                let a = Double(i) / 120 * 2 * .pi + .pi / 2, d = 1 + sin(a) * sin(a)
                let point = CGPoint(x: rect.midX + rect.width / 2 * cos(a) / d, y: rect.midY + rect.height * 1.4 * sin(a) * cos(a) / d)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}
