import SwiftUI

/// Short welcome pages shown once, before the first-run currency choice.
struct IntroView: View {
    let onFinish: () -> Void
    @State private var page = 0
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Page: Identifiable {
        let id: Int
        let symbol: String?          // nil = the app icon
        let tint: Color
        let title: String
        let text: String
        var isOffer = false
    }

    // Shades of teal for the page icons, so the whole intro stays in one colour family.
    private static let teal1 = Color(light: 0x2F9C9C, dark: 0x4FB8B6)
    private static let teal2 = Color(light: 0x2B8FA6, dark: 0x4BA9C0)
    private static let teal3 = Color(light: 0x34A58C, dark: 0x55BFA5)
    private static let teal4 = Color(light: 0x2A7F8C, dark: 0x45A0AE)

    private var pages: [Page] {
        [
            Page(id: 0, symbol: nil, tint: Self.teal1, title: "Hamyon",
                 text: "Личные финансы без лишнего: счета, траты и планы в одном месте. Всё хранится у вас на устройстве."),
            Page(id: 1, symbol: "creditcard.fill", tint: Self.teal2, title: "Счета",
                 text: "Заведите наличные, карты и вклады в нужных валютах. Переводы между счетами и пересчёт по курсу уже внутри."),
            Page(id: 2, symbol: "square.and.pencil", tint: Self.teal3, title: "Записи",
                 text: "Вносите доходы и расходы за пару касаний: категория, метки, место и фото чека."),
            Page(id: 3, symbol: "chart.bar.fill", tint: Self.teal4, title: "Бюджеты",
                 text: "Задайте лимит на месяц и сразу видьте, сколько ещё можно потратить и что осталось."),
            Page(id: 4, symbol: "calendar.badge.clock", tint: Self.teal1, title: "Планы",
                 text: "Регулярные платежи, кредиты и долги: напомним заранее и покажем, сколько денег останется после них."),
            Page(id: 5, symbol: "target", tint: Self.teal2, title: "Цели",
                 text: "Копите на мечту: откладывайте со счёта и смотрите, как растёт накопление."),
            Page(id: 6, symbol: "chart.pie.fill", tint: Self.teal3, title: "Статистика",
                 text: "Графики и обзор года покажут, куда уходят деньги и как меняется баланс."),
            Page(id: 7, symbol: "lock.shield.fill", tint: Self.teal4, title: "Только у вас",
                 text: "Без регистрации и рекламы. Данные остаются на устройстве, а копию можно сохранить файлом в любой момент."),
            Page(id: 8, symbol: "sparkles", tint: Self.teal1, title: "Hamyon Плюс",
                 text: "Откройте все возможности приложения.", isOffer: true)
        ]
    }

    private var last: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Пропустить") { onFinish() }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .opacity(last ? 0 : 1)
                    .disabled(last)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .frame(height: 44)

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
                Button("Включить Плюс (проверка)") { Entitlements.shared.isPlus = true; onFinish() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.bottom, 10)
            }
            #endif
            Button { last ? onFinish() : move(to: page + 1) } label: {
                Text(last ? "Продолжить бесплатно" : "Дальше")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.accentStrong, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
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
        if item.isOffer { offerView(item) } else { simpleView(item) }
    }

    private func offerView(_ item: Page) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "sparkles")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(
                        LinearGradient(colors: [item.tint.opacity(0.95), item.tint.opacity(0.62)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: item.tint.opacity(0.35), radius: 14, y: 6)
                    .accessibilityHidden(true)
                VStack(spacing: 6) {
                    Text(item.title).font(.largeTitle.weight(.bold))
                    Text(item.text).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(PlusBenefits.all, id: \.1) { icon, text in
                        Label(text, systemImage: icon).labelStyle(BenefitLabelStyle())
                    }
                }
                .card()
                Text("Без Плюса приложение остаётся рабочим: уведомления, валюты и копии данных бесплатны навсегда. Подписку можно оформить позже в настройках.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
    }

    private func simpleView(_ item: Page) -> some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)
            if let symbol = item.symbol {
                Image(systemName: symbol)
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 120, height: 120)
                    .background(
                        LinearGradient(colors: [item.tint.opacity(0.95), item.tint.opacity(0.62)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .shadow(color: item.tint.opacity(0.35), radius: 18, y: 8)
                    .accessibilityHidden(true)
            } else {
                BrandIcon(size: 132)
            }
            VStack(spacing: 12) {
                Text(item.title)
                    .font(.largeTitle.weight(.bold))
                Text(item.text)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 32)
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
    }
}
