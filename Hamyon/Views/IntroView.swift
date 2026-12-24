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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

    private let pages: [Page] = [
        Page(id: 0, scene: .hello, title: "Hamyon", text: "Все ваши деньги, траты и планы в одном месте."),
        Page(id: 1, scene: .accounts, title: "Все счета рядом", text: "Наличные, карты и вклады в разных валютах. Общий баланс считается сам."),
        Page(id: 2, scene: .records, title: "Запись за пару касаний", text: "Сумма, категория, готово. Можно приложить фото чека."),
        Page(id: 3, scene: .budget, title: "Бюджет под контролем", text: "Задайте лимит и сразу видьте, сколько ещё можно потратить."),
        Page(id: 4, scene: .plans, title: "Платежи без сюрпризов", text: "Напомним заранее о счетах, кредитах и долгах."),
        Page(id: 5, scene: .goals, title: "Копите на мечту", text: "Откладывайте понемногу и смотрите, как цель приближается."),
        Page(id: 6, scene: .statistics, title: "Куда уходят деньги", text: "Понятные графики по категориям и месяцам."),
        Page(id: 7, scene: .privacy, title: "Только у вас", text: "Данные хранятся на вашем устройстве, а не на чужом сервере."),
        Page(id: 8, scene: nil, title: "Hamyon Плюс", text: "Больше возможностей, когда они понадобятся."),
    ]

    private var last: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            // The offer is the last page: there is nothing left to skip, its story gets the height.
            if !last {
                Button("Пропустить") { onFinish(page) }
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
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -40 { move(to: page + 1) }
                else if value.translation.width > 40 { move(to: page - 1) }
            })

            HStack(spacing: 8) {
                ForEach(pages) { item in
                    Capsule()
                        .fill(item.id == page ? Palette.accent : Color.secondary.opacity(0.3))
                        .frame(width: item.id == page ? 20 : 7, height: 7)
                }
            }
            .padding(.bottom, 22)
            .accessibilityHidden(true)

            #if DEBUG
            if last {
                Button("Включить Плюс (проверка)") { Entitlements.shared.isPlus = true; onFinish(page) }
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.bottom, 10)
            }
            #endif
            Button { last ? onFinish(page) : move(to: page + 1) } label: {
                PrimaryLabel(title: last ? "Продолжить бесплатно" : "Дальше")
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topLeading) {
            if page > 0 { BackArrow { move(to: page - 1) }.transition(.opacity) }
        }
        .background { AppBackground() }
        .accessibilityElement(children: .contain)
    }

    private func move(to new: Int) {
        guard new >= 0, new < pages.count, new != page else { return }
        forward = new > page
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.86)) { page = new }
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
                PlusTitle(font: .app(size: 30, weight: .bold), wave: wave)
            }
            // Clear of the back arrow.
            .padding(.leading, 40)
            Text(item.text).font(.app(size: 14)).foregroundStyle(Palette.note).multilineTextAlignment(.center)
            PlusStory(fills: true) { wave += 1 }
            Text("Уведомления, валюты и копии данных бесплатны всегда. Плюс можно включить позже в настройках.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.note)
                .multilineTextAlignment(.center)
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
