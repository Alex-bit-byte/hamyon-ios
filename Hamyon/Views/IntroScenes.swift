import SwiftUI

/// The moving pictures of the welcome pages. Each is drawn from the seconds since its page opened,
/// so nothing is stored between frames, and with reduced motion the finished picture simply stands still.
enum IntroScene {
    case hello, accounts, records, budget, plans, goals, statistics, privacy

    var glow: [Color] {
        switch self {
        case .hello: [AppColors.color(6), AppColors.color(2)]
        case .accounts: [AppColors.color(2), AppColors.color(3)]
        case .records: [AppColors.color(1), AppColors.color(7)]
        case .budget: [AppColors.color(0), AppColors.color(6)]
        case .plans: [AppColors.color(3), AppColors.color(2)]
        case .goals: [AppColors.color(4), AppColors.color(1)]
        case .statistics: [AppColors.color(7), AppColors.color(3)]
        case .privacy: [AppColors.color(6), AppColors.color(0)]
        }
    }
}

struct IntroSceneView: View {
    let scene: IntroScene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    /// The pictures are drawn on a square of this side and scaled to the room there is.
    private static let side: CGFloat = 320

    var body: some View {
        GeometryReader { area in
            let scale = min(area.size.width, area.size.height) / Self.side
            // Any moment well after the entrance, the same every time.
            if reduceMotion {
                picture(5.4, scale: scale, in: area.size)
            } else {
                TimelineView(.animation) { context in
                    picture(max(0, context.date.timeIntervalSince(start)), scale: scale, in: area.size)
                }
            }
        }
        .accessibilityHidden(true)
        .dynamicTypeSize(.large)
        .onAppear { start = .now }
    }

    private func picture(_ t: Double, scale: CGFloat, in size: CGSize) -> some View {
        ZStack {
            glow(t)
            switch scene {
            case .hello: HelloScene(t: t)
            case .accounts: AccountsScene(t: t)
            case .records: RecordsScene(t: t)
            case .budget: BudgetScene(t: t)
            case .plans: PlansScene(t: t)
            case .goals: GoalsScene(t: t)
            case .statistics: StatisticsScene(t: t)
            case .privacy: PrivacyScene(t: t)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .scaleEffect(scale)
        .frame(width: size.width, height: size.height)
    }

    /// Two soft lights that wander slowly behind the picture.
    private func glow(_ t: Double) -> some View {
        ZStack {
            light(scene.glow[0]).offset(x: -60 + 22 * sin(t * 0.6), y: -45 + 18 * cos(t * 0.5))
            light(scene.glow[1]).offset(x: 62 + 20 * cos(t * 0.45), y: 55 + 22 * sin(t * 0.55))
        }
        .opacity(Motion.ease(t, 0, 0.8))
    }

    private func light(_ color: Color) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(0.42), color.opacity(0)], center: .center, startRadius: 0, endRadius: 150))
            .frame(width: 300, height: 300)
    }
}

// MARK: - Motion

enum Motion {
    /// 0 before `start`, 1 after `length`, slowing down at the end.
    static func ease(_ t: Double, _ start: Double, _ length: Double) -> Double {
        let part = min(1, max(0, (t - start) / length))
        return 1 - pow(1 - part, 3)
    }

    /// As `ease`, but goes a little over 1 and comes back.
    static func pop(_ t: Double, _ start: Double, _ length: Double = 0.55) -> Double {
        let part = min(1, max(0, (t - start) / length)) - 1
        return max(0, 1 + 2.4 * part * part * part + 1.4 * part * part)
    }

    /// A slow sway around zero.
    static func sway(_ t: Double, _ size: Double, speed: Double = 1.4, shift: Double = 0) -> Double { sin(t * speed + shift) * size }

    static func number(_ value: Double) -> String {
        Int(value.rounded()).formatted(.number.locale(Language.shared.locale))
    }
}

extension View {
    /// The panel the pictures are built of.
    func scenePanel(_ radius: CGFloat = 24) -> some View {
        background(Color.cardBackground, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.primary.opacity(0.07)) }
            .shadow(color: .black.opacity(0.16), radius: 18, y: 10)
    }

    func popIn(_ amount: Double) -> some View { scaleEffect(max(0.001, amount)).opacity(min(1, amount * 1.6)) }
}

struct SceneBadge: View {
    let icon: String
    let color: Color
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [color.mix(with: .white, by: 0.18), color], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .shadow(color: color.opacity(0.4), radius: 8, y: 4)
    }
}

// MARK: - Pages

/// The app icon with what money goes on circling around it.
private struct HelloScene: View {
    let t: Double
    private let inner = [("cart.fill", 0), ("car.fill", 3), ("cup.and.saucer.fill", 1)]
    private let outer = [("house.fill", 2), ("gift.fill", 7), ("airplane", 6), ("pawprint.fill", 4), ("heart.fill", 5)]

    var body: some View {
        ZStack {
            ring(98, 0.2)
            ring(146, 0.35)
            orbit(inner, radius: 98, size: 40, speed: 0.22, start: 0.35)
            orbit(outer, radius: 146, size: 34, speed: -0.15, start: 0.55)
            BrandIcon(size: 112).splashDestination()
        }
    }

    private func ring(_ radius: CGFloat, _ start: Double) -> some View {
        Circle()
            .strokeBorder(Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [3, 6]))
            .frame(width: radius * 2, height: radius * 2)
            .popIn(Motion.ease(t, start, 0.7))
    }

    private func orbit(_ items: [(String, Int)], radius: Double, size: CGFloat, speed: Double, start: Double) -> some View {
        ForEach(items.indices, id: \.self) { i in
            let out = Motion.pop(t, start + Double(i) * 0.1, 0.8)
            let angle = Double(i) / Double(items.count) * 2 * .pi - .pi / 2 + t * speed
            SceneBadge(icon: items[i].0, color: AppColors.color(items[i].1), size: size)
                .popIn(out)
                .offset(x: cos(angle) * radius * out, y: sin(angle) * radius * out)
        }
    }
}

/// Three accounts fan out and their total counts up; the roubles are turned into the main currency, dollars.
private struct AccountsScene: View {
    let t: Double

    var body: some View {
        ZStack {
            card(tr("Наличные"), "banknote.fill", "850 $", [0x1F8556, 0x35A56F], order: 0)
            card(tr("Карта"), "creditcard.fill", t.truncatingRemainder(dividingBy: 5) > 3.2 ? "≈ 600 $" : "48 000 ₽", [0x2F6BC4, 0x5B95E6], order: 1)
            card(tr("Вклад"), "dollarsign.circle.fill", "1 200 $", [0x6A4BC4, 0x9A7BEA], order: 2)
            VStack(spacing: 2) {
                Text("Общий баланс").font(.app(size: 13, weight: .semibold)).foregroundStyle(Palette.note)
                Text(Motion.number(2_650 * Motion.ease(t, 0.9, 1.4)) + " $")
                    .font(.app(size: 28, weight: .bold).monospacedDigit())
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 12)
            .scenePanel(22)
            .popIn(Motion.pop(t, 0.7))
            .offset(y: 118 + Motion.sway(t, 3))
        }
    }

    private func card(_ name: String, _ icon: String, _ sum: String, _ hex: [UInt32], order: Int) -> some View {
        let i = Double(order)
        let shown = Motion.pop(t, 0.1 + i * 0.16, 0.8)
        return VStack(alignment: .leading) {
            HStack {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(name).font(.app(size: 15, weight: .semibold))
                Spacer()
                Text(sum).font(.app(size: 17, weight: .bold).monospacedDigit())
            }
            Spacer()
            HStack(spacing: 5) {
                ForEach(0..<4, id: \.self) { _ in Circle().frame(width: 5, height: 5) }
                Spacer()
            }
            .opacity(0.6)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(width: 236, height: 128)
        .background(LinearGradient(colors: hex.map { Color(light: $0, dark: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.22)) }
        .shadow(color: .black.opacity(0.22), radius: 12, y: 6)
        .rotationEffect(.degrees((i - 1) * -5 * shown + Motion.sway(t, 0.8, shift: i)))
        .offset(x: (i - 1) * 10, y: (1 - shown) * 180 - 92 + i * 54 + Motion.sway(t, 3, shift: i * 0.9))
        .opacity(min(1, shown * 2))
    }
}

/// A sum is typed, its category lights up, a tick: three everyday records in turn.
private struct RecordsScene: View {
    let t: Double
    private static let turn = 2.6
    private let items: [(name: String, icon: String, sum: String, currency: String, color: Int)] = [
        (tr("Кофе"), "cup.and.saucer.fill", "4", "$", 1), (tr("Такси"), "car.fill", "350", "₽", 3),
        (tr("Продукты"), "cart.fill", "45", "$", 0), (tr("Подарки"), "gift.fill", "1500", "₽", 7),
    ]

    var body: some View {
        let time = max(0, t - 0.6)
        let index = Int(time / Self.turn) % items.count
        let step = time.truncatingRemainder(dividingBy: Self.turn)
        let item = items[index]
        let typed = String(item.sum.prefix(Int(max(0, step - 0.15) / 0.18)))
        let chosen = step > 1.0
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                SceneBadge(icon: chosen ? item.icon : "questionmark", color: chosen ? AppColors.color(item.color) : AppColors.color(11), size: 50)
                    .scaleEffect(chosen ? 0.6 + 0.4 * Motion.pop(step, 1.0, 0.4) : 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text(chosen ? item.name : tr("Расход")).font(.app(size: 14, weight: .semibold)).foregroundStyle(Palette.note)
                    HStack(spacing: 3) {
                        Text(typed.isEmpty ? "0" : typed).font(.app(size: 34, weight: .bold).monospacedDigit()).opacity(typed.isEmpty ? 0.3 : 1)
                        if !chosen {
                            Capsule().fill(Palette.accent).frame(width: 3, height: 30).opacity(sin(t * 9) > -0.2 ? 1 : 0.1)
                        }
                        Text(item.currency).font(.app(size: 18, weight: .bold)).foregroundStyle(Palette.note).padding(.leading, 3)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white, Palette.income)
                    .popIn(step > 1.5 ? Motion.pop(step, 1.5, 0.45) : 0)
            }
            .padding(18)
            .frame(width: 290)
            .scenePanel()
            HStack(spacing: 10) {
                ForEach(items.indices, id: \.self) { i in
                    let on = chosen && i == index
                    let color = AppColors.color(items[i].color)
                    VStack(spacing: 7) {
                        Image(systemName: items[i].icon)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(on ? .white : color)
                            .frame(width: 44, height: 44)
                            .background(on ? color : color.opacity(0.16), in: Circle())
                        Text(items[i].name).font(.app(size: 10.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(width: 65, height: 86)
                    .scenePanel(18)
                    // Pressed like a finger would.
                    .scaleEffect(on ? 0.9 + 0.14 * Motion.pop(step, 1.0, 0.35) : 1)
                    .popIn(Motion.pop(t, 0.2 + Double(i) * 0.08))
                }
            }
        }
        .popIn(0.6 + 0.4 * Motion.pop(t, 0, 0.6))
        .offset(y: Motion.sway(t, 3))
    }
}

/// The month's limit fills up around what is still free to spend.
private struct BudgetScene: View {
    let t: Double

    var body: some View {
        let part = 0.64 * Motion.ease(t, 0.3, 1.5)
        VStack(spacing: 20) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 20)
                Circle().trim(from: 0, to: part)
                    .stroke(AngularGradient(colors: [AppColors.color(6), AppColors.color(0), AppColors.color(8)], center: .center,
                                            startAngle: .zero, endAngle: .degrees(240)),
                            style: StrokeStyle(lineWidth: 20, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().fill(.white).frame(width: 9, height: 9)
                    .offset(y: -88).rotationEffect(.degrees(part * 360))
                VStack(spacing: 1) {
                    Text("Ещё можно").font(.app(size: 13, weight: .semibold)).foregroundStyle(Palette.note)
                    Text(Motion.number(1000 * (1 - part))).font(.app(size: 36, weight: .bold).monospacedDigit())
                    Text("из 1 000 $").font(.app(size: 13)).foregroundStyle(Palette.note)
                }
            }
            .frame(width: 176, height: 176)
            .popIn(0.5 + 0.5 * Motion.pop(t, 0, 0.6))
            HStack(spacing: 12) {
                limit("cart.fill", tr("Продукты"), 0, 0.72, 0.8)
                limit("fork.knife", tr("Кафе"), 1, 0.46, 1.0)
            }
        }
        .offset(y: Motion.sway(t, 3))
    }

    private func limit(_ icon: String, _ name: String, _ color: Int, _ value: Double, _ start: Double) -> some View {
        let tint = AppColors.color(color)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: icon).foregroundStyle(tint)
                Text(name)
            }
            .font(.app(size: 13, weight: .semibold))
            Capsule().fill(tint.opacity(0.18)).frame(width: 106, height: 8)
                .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: max(8, 106 * value * Motion.ease(t, start + 0.2, 1.1)), height: 8) }
        }
        .padding(14)
        .scenePanel(20)
        .popIn(Motion.pop(t, start - 0.3))
    }
}

/// A month with its payments marked, and the reminder that comes down ahead of one.
private struct PlansScene: View {
    let t: Double
    private let marks: [Int: (String, Int)] = [4: ("wifi", 6), 10: ("house.fill", 2), 17: ("creditcard.fill", 5), 23: ("person.2.fill", 3)]

    var body: some View {
        // The reminder comes, stays and leaves, again and again.
        let loop = max(0, t - 1.1).truncatingRemainder(dividingBy: 5.2)
        let shown = t < 1.1 ? 0 : Motion.pop(loop, 0, 0.6) * (1 - Motion.ease(loop, 4.5, 0.5))
        ZStack {
            VStack(spacing: 12) {
                HStack {
                    Text("Декабрь").font(.app(size: 17, weight: .bold))
                    Spacer()
                    Image(systemName: "calendar").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.accent)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(31), spacing: 5), count: 7), spacing: 5) {
                    ForEach(0..<28, id: \.self) { day in cell(day) }
                }
            }
            .padding(18)
            .frame(width: 284)
            .scenePanel()
            .popIn(0.7 + 0.3 * Motion.pop(t, 0, 0.6))
            .offset(y: 28)
            HStack(spacing: 12) {
                SceneBadge(icon: "bell.fill", color: AppColors.color(4), size: 40)
                    .rotationEffect(.degrees(sin(loop * 22) * 16 * max(0, 1 - loop / 1.5)), anchor: .top)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Завтра платёж").font(.app(size: 15, weight: .bold))
                    Text("Интернет · 600 ₽").font(.app(size: 13)).foregroundStyle(Palette.note)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(width: 252)
            .scenePanel(22)
            .offset(y: -122 - 40 * (1 - shown))
            .opacity(min(1, shown * 1.5))
        }
        .offset(y: Motion.sway(t, 2.5))
    }

    private func cell(_ day: Int) -> some View {
        let mark = marks[day]
        let color = AppColors.color(mark?.1 ?? 11)
        let on = Motion.pop(t, 0.6 + Double(day) * 0.03)
        return ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.05))
            if let mark {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color).popIn(on)
                Image(systemName: mark.0).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).popIn(on)
            } else {
                Text("\(day + 1)").font(.app(size: 12, weight: .semibold)).foregroundStyle(Palette.note)
            }
        }
        .frame(width: 31, height: 31)
    }
}

/// Coins drop in one after another and the ring around the dream closes.
private struct GoalsScene: View {
    let t: Double
    private static let gap = 0.9, coins = 5

    var body: some View {
        // Every coin adds its share when it lands; then all over again.
        let loop = max(0, t - 0.5).truncatingRemainder(dividingBy: Self.gap * Double(Self.coins) + 2.6)
        let part = (0..<Self.coins).reduce(0.0) { $0 + Motion.ease(loop, Double($1) * Self.gap + 0.55, 0.5) } / Double(Self.coins)
        let done = part > 0.999
        ZStack {
            ForEach(0..<10, id: \.self) { i in
                let burst = done ? Motion.ease(loop, Double(Self.coins - 1) * Self.gap + 1.05, 0.9) : 0
                let angle = Double(i) / 10 * 2 * .pi
                Image(systemName: i.isMultiple(of: 2) ? "star.fill" : "circle.fill")
                    .font(.system(size: i.isMultiple(of: 2) ? 14 : 7))
                    .foregroundStyle(AppColors.color(i))
                    .offset(x: cos(angle) * (90 + 58 * burst), y: sin(angle) * (90 + 58 * burst) + 14)
                    .opacity(burst > 0 ? 1 - burst * 0.75 : 0)
            }
            ZStack {
                Circle().fill(Color.cardBackground).shadow(color: .black.opacity(0.16), radius: 18, y: 10)
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 16).padding(14)
                Circle().trim(from: 0, to: part)
                    .stroke(LinearGradient(colors: [AppColors.color(4), AppColors.color(1)], startPoint: .top, endPoint: .bottom),
                            style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(14)
                VStack(spacing: 4) {
                    Image(systemName: "airplane")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(AppColors.color(2))
                        .rotationEffect(.degrees(-18 + Motion.sway(t, 5)))
                    Text("\(Int((part * 100).rounded())) %").font(.app(size: 28, weight: .bold).monospacedDigit())
                    Text("Отпуск").font(.app(size: 13, weight: .semibold)).foregroundStyle(Palette.note)
                }
            }
            .frame(width: 196, height: 196)
            .scaleEffect(done ? 1.04 : 1)
            .popIn(0.6 + 0.4 * Motion.pop(t, 0, 0.6))
            .offset(y: 14)
            ForEach(0..<Self.coins, id: \.self) { i in
                let fall = min(1, max(0, (loop - Double(i) * Self.gap) / 0.6))
                Text(i.isMultiple(of: 2) ? "$" : "₽")
                    .font(.app(size: 17, weight: .heavy))
                    .foregroundStyle(Color(light: 0x7A4E00, dark: 0x7A4E00))
                    .frame(width: 34, height: 34)
                    .background(LinearGradient(colors: [Color(light: 0xFFE08A, dark: 0xFFE08A), Color(light: 0xF0B429, dark: 0xF0B429)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                    .overlay { Circle().strokeBorder(Color(light: 0xD99A12, dark: 0xD99A12), lineWidth: 1.5) }
                    // Turns over as it falls, faster and faster.
                    .scaleEffect(x: 0.35 + 0.65 * abs(cos(fall * 5)), y: 1)
                    .offset(x: Double(i - 2) * 16 * (1 - fall), y: -160 + 92 * fall * fall)
                    .opacity(t < 0.5 || fall <= 0 || fall >= 1 ? 0 : min(1, fall * 6))
            }
        }
    }
}

/// The spending ring is drawn slice by slice, the balance line under it from left to right.
private struct StatisticsScene: View {
    let t: Double
    private let slices: [(part: Double, color: Int, name: String)] = [(0.38, 0, tr("Продукты")), (0.26, 2, tr("Жильё")), (0.2, 1, tr("Кафе")), (0.16, 7, tr("Покупки"))]
    private let line: [CGFloat] = [0.75, 0.55, 0.65, 0.35, 0.48, 0.2, 0.08]

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 20) {
                donut.frame(width: 124, height: 124)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(slices.indices, id: \.self) { i in
                        let shown = Motion.ease(t, 0.5 + Double(i) * 0.22, 0.5)
                        HStack(spacing: 7) {
                            Circle().fill(AppColors.color(slices[i].color)).frame(width: 9, height: 9)
                            Text(slices[i].name).font(.app(size: 12.5, weight: .semibold)).lineLimit(1)
                        }
                        .offset(x: 14 * (1 - shown))
                        .opacity(shown)
                    }
                }
                .frame(width: 92, alignment: .leading)
            }
            .padding(18)
            .frame(width: 288)
            .scenePanel()
            .popIn(0.7 + 0.3 * Motion.pop(t, 0, 0.6))
            chart
                .frame(width: 252, height: 74)
                .padding(18)
                .scenePanel()
                .popIn(Motion.pop(t, 0.35))
        }
        .offset(y: Motion.sway(t, 3))
    }

    private var donut: some View {
        let drawn = Motion.ease(t, 0.3, 1.5)
        // The slices take turns to stand out.
        let raised = t > 2.2 ? Int((t - 2.2) / 1.3) % slices.count : -1
        return ZStack {
            ForEach(slices.indices, id: \.self) { i in
                let from = slices[..<i].reduce(0) { $0 + $1.part }
                Circle()
                    .trim(from: min(drawn, from + 0.008), to: min(drawn, from + slices[i].part - 0.008))
                    .stroke(AppColors.color(slices[i].color), style: StrokeStyle(lineWidth: raised == i ? 26 : 20))
                    .animation(.easeInOut(duration: 0.3), value: raised)
            }
            .rotationEffect(.degrees(-90))
            Text(raised < 0 ? "100 %" : "\(Int((slices[raised].part * 100).rounded())) %").font(.app(size: 20, weight: .bold).monospacedDigit())
        }
        .padding(13)
    }

    private var chart: some View {
        GeometryReader { area in
            let points = line.enumerated().map { CGPoint(x: area.size.width * CGFloat($0.offset) / CGFloat(line.count - 1), y: area.size.height * $0.element) }
            let drawn = Motion.ease(t, 0.8, 1.6)
            let curve = Path { path in
                path.move(to: points[0])
                for (a, b) in zip(points, points.dropFirst()) {
                    let middle = (a.x + b.x) / 2
                    path.addCurve(to: b, control1: CGPoint(x: middle, y: a.y), control2: CGPoint(x: middle, y: b.y))
                }
            }
            let part = curve.trimmedPath(from: 0, to: max(0.001, drawn))
            let end = part.currentPoint ?? points[0]
            Path { path in
                path.addPath(part)
                path.addLine(to: CGPoint(x: end.x, y: area.size.height))
                path.addLine(to: CGPoint(x: points[0].x, y: area.size.height))
                path.closeSubpath()
            }
            .fill(LinearGradient(colors: [Palette.chart.opacity(0.3), Palette.chart.opacity(0)], startPoint: .top, endPoint: .bottom))
            part.stroke(Palette.chart, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            Circle().fill(Palette.chart.opacity(0.25)).frame(width: 20 + Motion.sway(t, 4, speed: 4), height: 20 + Motion.sway(t, 4, speed: 4)).position(end)
            Circle().fill(Palette.chart).frame(width: 10, height: 10).position(end)
        }
    }
}

/// The phone locks itself and the money stays inside, waves of protection around it.
private struct PrivacyScene: View {
    let t: Double

    var body: some View {
        let locked = t > 1.0
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let wave = locked ? ((t - 1.0) / 3.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1) : 0
                RoundedRectangle(cornerRadius: 34 + 40 * wave, style: .continuous)
                    .strokeBorder(Palette.accent.opacity(locked ? 0.4 * (1 - wave) : 0), lineWidth: 2)
                    .frame(width: 138 + 150 * wave, height: 226 + 90 * wave)
            }
            VStack(spacing: 14) {
                Capsule().fill(Color.primary.opacity(0.18)).frame(width: 40, height: 6)
                Spacer(minLength: 0)
                Image(systemName: locked ? "lock.fill" : "lock.open.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 78, height: 78)
                    .background(LinearGradient(colors: [Palette.accentStrong, Palette.accentStrong.mix(with: Palette.accent, by: 0.6)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                    .scaleEffect(locked ? 0.8 + 0.2 * Motion.pop(t, 1.0, 0.45) : 1)
                Text(Motion.number(2_650) + " $").font(.app(size: 17, weight: .bold)).blur(radius: 6 * Motion.ease(t, 1.0, 0.5))
                Spacer(minLength: 0)
            }
            .padding(.vertical, 14)
            .frame(width: 138, height: 226)
            .scenePanel(34)
            .popIn(0.6 + 0.4 * Motion.pop(t, 0, 0.6))
            chip("lock.shield.fill", tr("Защита входа"), 3).popIn(Motion.pop(t, 1.3)).offset(x: -82, y: -74 + Motion.sway(t, 4))
            chip("nosign", tr("Без рекламы"), 5).popIn(Motion.pop(t, 1.5)).offset(x: 94, y: 46 + Motion.sway(t, 4, shift: 2))
            chip("doc.fill", tr("Копия в файл"), 2).popIn(Motion.pop(t, 1.7)).offset(x: -74, y: 96 + Motion.sway(t, 4, shift: 4))
        }
    }

    private func chip(_ icon: String, _ text: String, _ color: Int) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).foregroundStyle(AppColors.color(color))
            Text(text)
        }
        .font(.app(size: 12.5, weight: .bold))
        .fixedSize()
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .scenePanel(18)
    }
}
