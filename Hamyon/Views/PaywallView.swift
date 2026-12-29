import SwiftUI

/// What the subscription opens and what it costs, with the reason it was shown.
struct PaywallView: View {
    /// Nil when opened from Settings or the welcome pages, with no feature in mind.
    let feature: PlusFeature?
    @Environment(\.dismiss) private var dismiss
    @State private var wave = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 14) {
                            Image(systemName: feature?.icon ?? "star.fill")
                                .font(.app(.title2).weight(.bold))
                                .foregroundStyle(Palette.accent)
                                .frame(width: 52, height: 52)
                                .background(Palette.accent.opacity(0.16), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                PlusTitle(font: .app(.title2).weight(.bold), wave: wave)
                                if let feature { Text(feature.title).font(.app(.headline)) }
                            }
                        }
                        Text(feature?.message ?? tr("Больше возможностей, когда они понадобятся.")).foregroundStyle(Palette.note)
                    }
                    PlusStory(first: feature) { wave += 1 }
                    PlusOffers { dismiss() }
                    Text("Уведомления, валюты, страховочные копии и резервная копия данных остаются бесплатными. Если подписка закончится, ничего не удалится: просто нельзя будет добавлять новое сверх лимита.")
                        .font(.app(.footnote)).foregroundStyle(Palette.note)
                    #if DEBUG
                    if !Entitlements.shared.isPlus {
                        Button {
                            Entitlements.shared.debugPlus = true
                            dismiss()
                        } label: {
                            Text("Включить Плюс (проверка)").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    #endif
                    Button(PlusShop.shared.plan == nil ? "Не сейчас" : "Готово") { dismiss() }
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

extension View {
    /// Shows the subscription screen when `feature` is set.
    func paywall(_ feature: Binding<PlusFeature?>) -> some View {
        sheet(item: feature) { PaywallView(feature: $0).appAppearance() }
    }

    /// Without the subscription the content is blurred under a lock; a tap opens the subscription screen.
    /// `open`: this very content is free (the chart of the current month).
    func plusLocked(_ feature: PlusFeature, height: CGFloat = 320, open: Bool = false) -> some View {
        modifier(PlusLock(feature: feature, height: height, open: open))
    }
}

private struct PlusLock: ViewModifier {
    let feature: PlusFeature
    let height: CGFloat
    let open: Bool
    @State private var paywall: PlusFeature?

    func body(content: Content) -> some View {
        if open || Entitlements.shared.isPlus {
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
                            Image(systemName: "lock.fill").font(.app(.title2).weight(.bold))
                            Text(feature.title).font(.app(.headline))
                            Text("Доступно по подписке").font(.app(.footnote)).foregroundStyle(Palette.note)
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
