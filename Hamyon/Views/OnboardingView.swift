import SwiftUI
import UniformTypeIdentifiers

/// First launch: pick the main currency; the app then makes a cash account and the starting categories.
struct OnboardingView: View {
    /// Back to the welcome pages.
    let onBack: () -> Void
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var base = "TJS"
    @State private var restoring = false
    /// The second page: what the app is needed for.
    @State private var choosingMode = false
    @State private var mode = AppSettings.suggestedMode

    /// UI tests start straight in the mode they ask for, unless they check this page.
    private static let asksMode: Bool = {
        let arguments = ProcessInfo.processInfo.arguments
        return !arguments.contains("-HamyonInMemory") || arguments.contains("-HamyonAskMode")
    }()
    @State private var problem: String?

    private var modePage: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Text("Что вам нужно?").font(.app(size: 28, weight: .bold))
                    Text("Режим можно сменить в любой момент в настройках.")
                        .font(.app(.subheadline)).foregroundStyle(Palette.note).multilineTextAlignment(.center)
                }
                ModeCards(selection: $mode)
            }
            .padding(24)
            .padding(.top, 36)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    private func start() {
        if Self.asksMode { AppSettings.shared.mode = mode }
        store.setUp(base: base)
    }

    var body: some View {
        Group {
            if choosingMode { modePage } else { currencyPage }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                Button {
                    if Self.asksMode, !choosingMode { withAnimation { choosingMode = true } } else { start() }
                } label: {
                    PrimaryLabel(title: Self.asksMode && !choosingMode ? "Далее" : "Начать")
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                if !choosingMode {
                    Button("Загрузить резервную копию…") { restoring = true }.frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
        .overlay(alignment: .topLeading) {
            BackArrow {
                if choosingMode { withAnimation { choosingMode = false } } else { onBack() }
            }
        }
        .background { AppBackground() }
        .fileImporter(isPresented: $restoring, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                try store.restore(from: Data(contentsOf: url))
            } catch {
                problem = "Не удалось загрузить копию: \(error.localizedDescription)"
            }
        }
        // After a reset the next screen is always Home, whatever was open before.
        .onAppear { router.resetToHome() }
        .alert("Копия", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("Понятно", role: .cancel) {}
        } message: { Text(problem ?? "") }
    }

    private var currencyPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 12) {
                    BrandIcon(size: 84).splashDestination()
                    Text("Hamyon").font(.app(size: 36, weight: .bold))
                    Text("Все счета, траты и планы в одном месте. Данные хранятся только на этом устройстве.")
                        .font(.app(size: 13))
                        .foregroundStyle(Palette.note)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Основная валюта").headingFont()
                    Text("В ней считаются общий баланс, статистика и бюджеты. Её можно сменить позже в «Настройки → Валюты», там же добавляются другие валюты.")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.note)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                        ForEach(CurrencyCatalog.all) { entry in
                            Button { base = entry.code } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(entry.code) · \(entry.symbol)").font(.app(.headline))
                                    Text(entry.name).font(.app(.caption)).foregroundStyle(Palette.note).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(base == entry.code ? Palette.accent.opacity(0.18) : Color.cardBackground,
                                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(base == entry.code ? Palette.accent : Color.cardStroke, lineWidth: base == entry.code ? 2 : 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(base == entry.code ? .isSelected : [])
                        }
                    }
                }
                .card()
            }
            .padding(24)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }
}
