import SwiftUI

/// On Home: the App Store has a newer version. Closed with the cross, it comes back only for the next one.
struct UpdateCard: View {
    let release: AppRelease

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.down.app.fill")
                    .font(.app(size: 24, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Вышла версия \(release.version)").font(.app(size: 16, weight: .bold))
                    if !release.notes.isEmpty {
                        Text(release.notes).font(.app(size: 14)).foregroundStyle(Palette.note).lineLimit(3)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Button { withAnimation(.easeOut(duration: 0.25)) { AppUpdate.shared.hideOffer() } } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Palette.note)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Скрыть")
            }
            Link(destination: release.page) {
                Text("Обновить")
                    .font(.app(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Palette.accentStrong, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Откроется App Store")
        }
        .card()
    }
}

/// Once after an update: what has changed.
struct WhatsNewView: View {
    let items: [NewsItem]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text("Что нового в Hamyon")
                    .font(.app(.title)).fontWeight(.bold)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(items) { item in
                        HStack(alignment: .top, spacing: 14) {
                            SceneBadge(icon: item.icon, color: AppColors.color(item.color), size: 42)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title).font(.app(.headline))
                                Text(item.text).font(.app(.subheadline)).foregroundStyle(Palette.note)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { dismiss() } label: { PrimaryLabel(title: tr("Понятно")) }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .frame(maxWidth: 520)
        }
        .background { AppBackground() }
        #if os(macOS)
        .frame(width: 460, height: 520)
        #endif
    }
}
