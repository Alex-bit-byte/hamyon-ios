import SwiftUI

/// Once, right after the main currency is chosen: what the reminders are for and one button that turns them on.
/// The system's own question comes only after that button, so nobody is asked about something they have not been told of.
struct ReminderOfferView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var asking = false
    @State private var forbidden = false

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                bell
                VStack(spacing: 10) {
                    Text("Не держите всё в голове")
                        .font(.app(.title)).fontWeight(.bold)
                        .accessibilityAddTraits(.isHeader)
                    Text("С напоминаниями проще управлять деньгами: платежи проходят вовремя, а бюджет не заканчивается внезапно.")
                        .font(.app(.body))
                        .foregroundStyle(Palette.note)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) {
                    card(0, icon: "calendar.badge.clock", color: 5, title: tr("Завтра: Интернет"), note: tr("Платежи и кредиты: накануне и в день"))
                    card(1, icon: "gauge.with.dots.needle.67percent", color: 4, title: tr("Бюджет «Продукты»: 80 %"), note: tr("Когда лимит почти потрачен"))
                    card(2, icon: "person.2.fill", color: 3, title: tr("Завтра срок долга"), note: tr("Чтобы вернуть или получить вовремя"))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .background { AppBackground() }
        .onAppear { shown = true }
        .alert(tr("Уведомления"), isPresented: $forbidden) {
            #if os(iOS)
            Button(tr("Открыть настройки")) {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            }
            #endif
            Button(tr("Понятно"), role: .cancel) {}
        } message: {
            Text("Уведомления для Hamyon запрещены в настройках системы. Разрешите их, чтобы напоминания приходили.")
        }
    }

    private var bell: some View {
        Image(systemName: "bell.badge.fill")
            .font(.system(size: 46, weight: .semibold))
            .symbolRenderingMode(.palette)
            .foregroundStyle(Palette.expense, .white)
            .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 2.5)), isActive: shown && !reduceMotion)
            .frame(width: 104, height: 104)
            .background(LinearGradient(colors: [Palette.accentStrong.mix(with: Palette.accent, by: 0.55), Palette.accentStrong],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .shadow(color: Palette.accentStrong.opacity(0.45), radius: 22, y: 10)
            .scaleEffect(shown || reduceMotion ? 1 : 0.6)
            .animation(.spring(response: 0.5, dampingFraction: 0.6), value: shown)
            .accessibilityHidden(true)
    }

    /// A reminder as it will look, with the reason it comes under it.
    private func card(_ place: Int, icon: String, color: Int, title: String, note: String) -> some View {
        HStack(spacing: 14) {
            SceneBadge(icon: icon, color: AppColors.color(color), size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(.headline))
                Text(note).font(.app(.subheadline)).foregroundStyle(Palette.note)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .scenePanel(22)
        .accessibilityElement(children: .combine)
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduceMotion ? 0 : 36)
        .animation(.spring(response: 0.55, dampingFraction: 0.78).delay(reduceMotion ? 0 : 0.25 + Double(place) * 0.14), value: shown)
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            Button(action: turnOn) { PrimaryLabel(title: tr("Включить уведомления")) }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            Button { finish() } label: { Text("Не сейчас").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accent)
            Text("Можно изменить в «Настройки → Уведомления».")
                .font(.app(.caption))
                .foregroundStyle(Palette.note)
                .multilineTextAlignment(.center)
        }
        .disabled(asking)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        // With large text the cards scroll under the buttons and fade there.
        .background {
            LinearGradient(stops: [.init(color: Color.screenBottom.opacity(0), location: 0), .init(color: .screenBottom, location: 0.14)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    private func turnOn() {
        asking = true
        Task {
            defer { asking = false }
            // Refused earlier: the system will not ask again, only its settings can change that.
            if await Notifier.shared.isForbidden() { forbidden = true; return }
            let allowed = await Notifier.shared.authorized()
            if allowed { ReminderSettings.shared.turnAllOn() }
            finish()
            if allowed { await Notifier.shared.reschedule(store.ownBook) }
        }
    }

    private func finish() {
        withAnimation(.easeInOut(duration: 0.3)) { ReminderSettings.shared.offered = true }
    }
}
