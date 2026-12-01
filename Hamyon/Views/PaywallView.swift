import SwiftUI

/// What the subscription opens, with the reason it was shown. Buying is not connected yet:
/// in Debug builds the button switches the subscription on for a look at the result.
struct PaywallView: View {
    let feature: PlusFeature
    @Environment(\.dismiss) private var dismiss

    private var benefits: [(String, String)] { PlusBenefits.all }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: feature.icon)
                            .font(.title.weight(.bold))
                            .foregroundStyle(Palette.accent)
                            .frame(width: 56, height: 56)
                            .background(Palette.accent.opacity(0.16), in: Circle())
                        Text("Hamyon Плюс").font(.title.weight(.bold))
                        Text(feature.title).font(.headline)
                        Text(feature.message).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(benefits, id: \.1) { icon, text in
                            Label(text, systemImage: icon).labelStyle(BenefitLabelStyle())
                        }
                    }
                    .card()
                    Text("Уведомления, валюты, страховочные копии и резервная копия данных остаются бесплатными. Если подписка закончится, ничего не удалится: просто нельзя будет добавлять новое сверх лимита.")
                        .font(.footnote).foregroundStyle(.secondary)
                    #if DEBUG
                    Button {
                        Entitlements.shared.isPlus = true
                        dismiss()
                    } label: {
                        Text("Включить Плюс (проверка)").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Palette.accentStrong)
                    #else
                    Text("Подписка появится в ближайшем обновлении.").font(.footnote).foregroundStyle(.secondary)
                    #endif
                    Button("Не сейчас") { dismiss() }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.accent)
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background { AppBackground() }
            .inlineTitle()
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 620)
            #endif
        }
    }
}

/// What the subscription opens; shared by the subscription screen and the welcome pages.
enum PlusBenefits {
    static let all: [(String, String)] = [
        ("wallet.bifold.fill", "Любое число счетов"),
        ("square.grid.2x2.fill", "Выбор подкатегорий в записях"),
        ("paintpalette.fill", "Все цвета и чёрный режим"),
        ("chart.pie.fill", "Графики и обзор года"),
        ("calendar.badge.clock", "Больше бюджетов, платежей, целей, долгов и кредитов"),
        ("magnifyingglass", "Поиск по сумме"),
        ("wand.and.stars", "Бюджет по вашим тратам"),
        ("photo.on.rectangle", "300 МБ для фото"),
        ("tablecells", "Выгрузка в CSV"),
    ]
}

struct BenefitLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon.foregroundStyle(Palette.accent).frame(width: 26)
            configuration.title
            Spacer(minLength: 0)
        }
    }
}

extension View {
    /// Shows the subscription screen when `feature` is set.
    func paywall(_ feature: Binding<PlusFeature?>) -> some View {
        sheet(item: feature) { PaywallView(feature: $0).appAppearance() }
    }

    /// Without the subscription the content is blurred under a lock; a tap opens the subscription screen.
    func plusLocked(_ feature: PlusFeature, height: CGFloat = 320) -> some View {
        modifier(PlusLock(feature: feature, height: height))
    }
}

private struct PlusLock: ViewModifier {
    let feature: PlusFeature
    let height: CGFloat
    @State private var paywall: PlusFeature?

    func body(content: Content) -> some View {
        if Entitlements.shared.isPlus {
            content
        } else {
            content
                .blur(radius: 9)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .frame(maxHeight: height, alignment: .top)
                .clipped()
                .overlay {
                    Button { paywall = feature } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "lock.fill").font(.title2.weight(.bold))
                            Text(feature.title).font(.headline)
                            Text("Доступно по подписке").font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 16)
                        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(feature.title): доступно по подписке")
                }
                .paywall($paywall)
        }
    }
}
