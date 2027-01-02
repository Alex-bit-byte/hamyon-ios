import SwiftUI

/// Short welcome pages shown once, before the first-run currency choice.
struct IntroView: View {
    static let lastPage = 8
    /// Given the page it was left from.
    let onFinish: (Int) -> Void
    @State private var page: Int
    @State private var forward = true
    /// Counts the finales of the offer: each sends a wave through its title.
    @State private var wave = 0
    /// The logo passage from the last welcome page to the offer, while it plays.
    @State private var bridge: PlusBridge.Stage?
    @State private var crossing: Task<Void, Never>?
    /// The page and its buttons give the screen to the logo.
    @State private var cleared = false
    /// Changed to start the story of the offer anew.
    @State private var storyRun = 0
    @State private var showingPrices = false
    @State private var offerIcon: CGRect?
    @State private var offerTitle: CGRect?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let space = "intro"

    init(start: Int?, onFinish: @escaping (Int) -> Void) {
        self.onFinish = onFinish
        // `-HamyonIntroPage 3` opens a page straight away, to look at it.
        #if DEBUG
        let first = min(Self.lastPage, max(0, UserDefaults.standard.integer(forKey: "HamyonIntroPage")))
        #else
        let first = 0
        #endif
        _page = State(initialValue: start ?? first)
    }

    private struct Page: Identifiable {
        let id: Int
        let scene: IntroScene?       // nil = the offer
        let title: String
        let text: String
    }

    private var pages: [Page] { [
        Page(id: 0, scene: .hello, title: "Hamyon", text: tr("Все ваши деньги, траты и планы в одном месте.")),
        Page(id: 1, scene: .accounts, title: tr("Все счета рядом"), text: tr("Наличные, карты и вклады в разных валютах. Общий баланс считается сам.")),
        Page(id: 2, scene: .records, title: tr("Запись за пару касаний"), text: tr("Сумма, категория, готово. Можно приложить фото чека.")),
        Page(id: 3, scene: .budget, title: tr("Бюджет под контролем"), text: tr("Задайте лимит и сразу видьте, сколько ещё можно потратить.")),
        Page(id: 4, scene: .plans, title: tr("Платежи без сюрпризов"), text: tr("Напомним заранее о счетах, кредитах и долгах.")),
        Page(id: 5, scene: .goals, title: tr("Копите на мечту"), text: tr("Откладывайте понемногу и смотрите, как цель приближается.")),
        Page(id: 6, scene: .statistics, title: tr("Куда уходят деньги"), text: tr("Понятные графики по категориям и месяцам.")),
        Page(id: 7, scene: .privacy, title: tr("Данные только ваши"), text: tr("Мы их не видим, не собираем и никому не передаём.")),
        Page(id: 8, scene: nil, title: tr("Hamyon Плюс"), text: tr("Больше возможностей, когда они понадобятся.")),
    ] }

    private var last: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            // The offer is the last page: there is nothing left to skip, its story gets the height.
            if !last {
                // Skips the tour, not the offer.
                Button("Пропустить") { move(to: pages.count - 1) }
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.note)
                    .buttonStyle(.plain)
                    .frame(height: 44)
                    .contentShape(Rectangle())
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            ZStack {
                ForEach(pages) { item in
                    if item.id == page {
                        pageView(item)
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .scaleEffect(cleared && !last && !reduceMotion ? 0.92 : 1)
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -40 { move(to: page + 1) }
                else if value.translation.width > 40 { move(to: page - 1) }
            })

            // The offer is not one of the welcome pages, so it has no dot.
            if !last {
                HStack(spacing: 8) {
                    ForEach(pages.dropLast()) { item in
                        Capsule()
                            .fill(item.id == page ? Palette.accent : Color.secondary.opacity(0.3))
                            .frame(width: item.id == page ? 20 : 7, height: 7)
                    }
                }
                .padding(.bottom, 22)
                .accessibilityHidden(true)
            }

            if last {
                Button { onFinish(page) } label: {
                    Text("Продолжить бесплатно")
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 2)
            }
            Button { if last { showingPrices = true } else { move(to: page + 1) } } label: {
                PrimaryLabel(title: last ? tr("Посмотреть цены") : tr("Дальше"))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topLeading) {
            if page > 0 { BackArrow { move(to: page - 1) }.transition(.opacity) } else { LanguageMenu() }
        }
        .opacity(cleared ? 0 : 1)
        .disabled(bridge != nil)
        .overlay {
            if let bridge {
                PlusBridge(stage: bridge, icon: offerIcon, title: offerTitle)
                    .contentShape(Rectangle())
                    // A tap goes straight to the offer.
                    .onTapGesture { crossing?.cancel() }
            }
        }
        .coordinateSpace(.named(Self.space))
        .background { AppBackground() }
        .accessibilityElement(children: .contain)
        .onDisappear { crossing?.cancel() }
        .sheet(isPresented: $showingPrices) { PaywallView(feature: nil).appAppearance() }
    }

    private func move(to new: Int) {
        guard new >= 0, new < pages.count, new != page, bridge == nil else { return }
        forward = new > page
        if new == pages.count - 1 { crossing = Task { await cross(to: new) }; return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.86)) { page = new }
    }

    /// The page leaves, the logo comes up, takes «Плюс» and lands in the header of the offer.
    /// When cancelled the pauses end at once, so the offer opens straight away.
    private func cross(to offer: Int) async {
        func pause(_ milliseconds: Int) async { try? await Task.sleep(for: .milliseconds(milliseconds)) }
        bridge = .empty
        withAnimation(.easeIn(duration: 0.25)) { cleared = true }
        await pause(260)
        // Laid out unseen, so the logo knows where to land.
        page = offer
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.3)) { bridge = .plus }
            await pause(1300)
            withAnimation(.easeOut(duration: 0.25)) { bridge = .empty }
            await pause(250)
            bridge = nil
            storyRun += 1
            withAnimation(.easeOut(duration: 0.3)) { cleared = false }
            return
        }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.68)) { bridge = .logo }
        await pause(850)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { bridge = .plus }
        await pause(1250)
        storyRun += 1
        withAnimation(.linear(duration: 0.65)) { bridge = .landing }
        withAnimation(.easeOut(duration: 0.45).delay(0.5)) { cleared = false }
        await pause(1100)
        // The real header takes over in the same place.
        bridge = nil
    }

    @ViewBuilder
    private func pageView(_ item: Page) -> some View {
        if let scene = item.scene { sceneView(item, scene) } else { offerView(item) }
    }

    private func offerView(_ item: Page) -> some View {
        // The story takes the height that is left; on a small screen the page scrolls.
        ViewThatFits(in: .vertical) {
            offer(item)
            ScrollView { offer(item) }
        }
    }

    private func offer(_ item: Page) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                BrandIcon(size: 48)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { offerIcon = $0 }
                PlusTitle(font: .app(size: 30, weight: .bold), wave: wave)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { offerTitle = $0 }
            }
            .opacity(bridge == nil ? 1 : 0)
            // Clear of the back arrow.
            .padding(.leading, 40)
            Text(item.text).font(.app(size: 14)).foregroundStyle(Palette.note).multilineTextAlignment(.center)
            PlusStory(fills: true) { wave += 1 }
                // Starts from its first step when the page comes into view, not while the logo is up.
                .id(storyRun)
                .offset(y: cleared && !reduceMotion ? 70 : 0)
            Text("Уведомления, валюты и копии данных бесплатны всегда. Плюс можно включить позже в настройках.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.note)
                .multilineTextAlignment(.center)
                .offset(y: cleared && !reduceMotion ? 70 : 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 18)
    }

    private func sceneView(_ item: Page, _ scene: IntroScene) -> some View {
        VStack(spacing: 20) {
            IntroSceneView(scene: scene)
                .frame(maxWidth: .infinity, maxHeight: 440)
                .padding(.horizontal, 16)
                .padding(.top, 12)
            VStack(spacing: 10) {
                Text(item.title)
                    .font(.app(size: 28, weight: .bold))
                    .minimumScaleFactor(0.7)
                Text(item.text)
                    .font(.app(.body))
                    .foregroundStyle(Palette.note)
            }
            .multilineTextAlignment(.center)
            // The text always keeps its height: on a small screen the picture gives way.
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 116, alignment: .top)
            .padding(.horizontal, 28)
        }
        .padding(.bottom, 14)
    }
}

/// One step back on the first screens, which have no navigation bar.
struct BackArrow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 32, height: 32)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("Назад")
        .padding(.leading, 16)
        .padding(.top, 4)
    }
}
