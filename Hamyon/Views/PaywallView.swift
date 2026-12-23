import SwiftUI

/// What the subscription opens, with the reason it was shown. Buying is not connected yet:
/// in Debug builds the button switches the subscription on for a look at the result.
struct PaywallView: View {
    let feature: PlusFeature
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: feature.icon)
                            .font(.app(.title).weight(.bold))
                            .foregroundStyle(Palette.accent)
                            .frame(width: 56, height: 56)
                            .background(Palette.accent.opacity(0.16), in: Circle())
                        Text("Hamyon Плюс").font(.app(.title).weight(.bold))
                        Text(feature.title).font(.app(.headline))
                        Text(feature.message).foregroundStyle(.secondary)
                    }
                    PlusBento()
                    Text("Уведомления, валюты, страховочные копии и резервная копия данных остаются бесплатными. Если подписка закончится, ничего не удалится: просто нельзя будет добавлять новое сверх лимита.")
                        .font(.app(.footnote)).foregroundStyle(.secondary)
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
                    Text("Подписка появится в ближайшем обновлении.").font(.app(.footnote)).foregroundStyle(.secondary)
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
                            Text("Доступно по подписке").font(.app(.footnote)).foregroundStyle(.secondary)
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
