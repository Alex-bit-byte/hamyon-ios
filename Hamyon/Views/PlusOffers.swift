import StoreKit
import SwiftUI

/// Prices, the buying button and everything the App Store asks to show beside them.
/// When the subscription is on, its term and the way to manage it instead.
struct PlusOffers: View {
    /// The subscription has just been bought here.
    var onBought: () -> Void = {}
    @Environment(\.purchase) private var purchase
    @Environment(\.openURL) private var openURL
    @State private var chosen = PlusShop.yearID
    @State private var busy = false
    @State private var managing = false

    private var shop: PlusShop { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let plan = shop.plan {
                active(plan)
            } else {
                switch shop.prices {
                case .loading: ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                case .failed: failed
                case .ready: offers
                }
            }
        }
        .task { await shop.loadPrices() }
        .alert(tr("Hamyon Плюс"), isPresented: Binding(get: { shop.message != nil }, set: { if !$0 { shop.message = nil } })) {
            Button(tr("Понятно"), role: .cancel) {}
        } message: {
            Text(shop.message ?? "")
        }
    }

    // MARK: Buying

    @ViewBuilder
    private var offers: some View {
        ForEach(shop.products) { card($0) }
        if let product = shop.products.first(where: { $0.id == chosen }) ?? shop.products.first {
            Button { buy(product) } label: {
                // The price is larger than the free month: the App Store turns down a screen that has it the other way round.
                PrimaryLabel(title: tr("Оформить за \(product.displayPrice) \(term(product))"),
                             note: shop.trialIDs.contains(product.id) ? tr("Первый месяц бесплатно") : nil)
                    .opacity(busy ? 0.5 : 1)
                    .overlay { if busy { ProgressView().tint(.white) } }
            }
            .buttonStyle(.plain)
            .disabled(busy)
            Group {
                if shop.trialIDs.contains(product.id) {
                    Text("Первый месяц бесплатно и со всеми возможностями, потом \(product.displayPrice) \(term(product)), пока вы не отмените подписку. Если отменить её в настройках аккаунта Apple не позже чем за 24 часа до конца месяца, ничего не спишется, а Плюс доработает этот месяц.")
                } else {
                    Text("Подписка продлевается сама, пока вы её не отмените. Отменить можно в настройках аккаунта Apple не позже чем за 24 часа до конца срока.")
                }
            }
            .font(.app(.footnote)).foregroundStyle(Palette.note)
        }
        links
    }

    private func card(_ product: Product) -> some View {
        let on = product.id == chosen
        return Button { chosen = product.id } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.app(.title3))
                    .foregroundStyle(on ? Palette.accent : Palette.note)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(product.id == PlusShop.yearID ? "Год" : "Месяц").font(.app(.headline))
                        if product.id == PlusShop.yearID, let saving {
                            Text("выгоднее на \(saving) %")
                                .font(.app(.caption).weight(.semibold))
                                .foregroundStyle(Palette.accent)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Palette.accent.opacity(0.16), in: Capsule())
                        }
                    }
                    if product.id == PlusShop.yearID {
                        Text("≈ \((product.price / 12).formatted(product.priceFormatStyle)) в месяц")
                            .font(.app(.footnote)).foregroundStyle(Palette.note)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(product.displayPrice).font(.app(.title3).weight(.bold))
                    Text(term(product)).font(.app(.footnote)).foregroundStyle(Palette.note)
                }
            }
            .padding(14)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(on ? Palette.accent : .clear, lineWidth: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func term(_ product: Product) -> String { product.id == PlusShop.yearID ? tr("в год") : tr("в месяц") }

    private var saving: Int? {
        guard let year = shop.products.first(where: { $0.id == PlusShop.yearID }),
              let month = shop.products.first(where: { $0.id == PlusShop.monthID }) else { return nil }
        return PlusShop.yearSaving(year: year.price, month: month.price)
    }

    private func buy(_ product: Product) {
        busy = true
        Task {
            do {
                if await shop.finish(try await purchase(product)) { onBought() }
            } catch {
                shop.purchaseFailed(error)
            }
            busy = false
        }
    }

    private var failed: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Цены не загрузились. Проверьте интернет и попробуйте ещё раз.").foregroundStyle(Palette.note)
            Button("Попробовать снова") { Task { await shop.loadPrices() } }
                .buttonStyle(.plain).foregroundStyle(Palette.accent)
            links
        }
    }

    private var links: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { linkButtons }
            VStack(alignment: .leading, spacing: 10) { linkButtons }
        }
        .font(.app(.footnote).weight(.semibold))
        .buttonStyle(.plain)
        .foregroundStyle(Palette.accent)
    }

    @ViewBuilder
    private var linkButtons: some View {
        Button("Восстановить покупки") {
            busy = true
            Task { await shop.restore(); busy = false }
        }
        .disabled(busy)
        Button("Условия") { openURL(LegalLinks.terms) }
        if let privacy = LegalLinks.privacy {
            Button("Конфиденциальность") { openURL(privacy) }
        }
    }

    // MARK: Already on

    private func term(_ plan: PlusShop.Plan, _ day: String) -> String {
        switch (plan.isTrial, plan.renews) {
        case (true, true):
            if let next = shop.products.first(where: { $0.id == plan.nextID }) {
                return tr("Бесплатно до \(day), потом \(next.displayPrice) \(term(next)). Чтобы ничего не списалось, отмените не позже чем за 24 часа до этого дня.")
            }
            return tr("Бесплатно до \(day), потом подписка станет платной. Чтобы ничего не списалось, отмените не позже чем за 24 часа до этого дня.")
        case (true, false): return tr("Подписка отменена, ничего не спишется. До \(day) все возможности работают.")
        case (false, true): return tr("Продлится \(day)")
        case (false, false): return tr("Действует до \(day), дальше не продлится")
        }
    }

    private func active(_ plan: PlusShop.Plan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Плюс подключён", systemImage: "checkmark.seal.fill")
                .font(.app(.headline)).foregroundStyle(Palette.accent)
            if let until = plan.until {
                let day = until.formatted(.dateTime.day().month(.wide).year().locale(Language.shared.locale))
                Text(term(plan, day)).foregroundStyle(Palette.note)
            }
            Button("Управлять подпиской") {
                #if os(iOS)
                managing = true
                #else
                openURL(LegalLinks.subscriptions)
                #endif
            }
            .buttonStyle(.plain).foregroundStyle(Palette.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #if os(iOS)
        .manageSubscriptionsSheet(isPresented: $managing)
        .onChange(of: managing) { if !managing { Task { await shop.recheck() } } }
        #endif
    }
}

enum LegalLinks {
    /// Apple's standard licence agreement, used until the app has its own.
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let subscriptions = URL(string: "https://apps.apple.com/account/subscriptions")!
    /// The site from `site/`, for example "https://example.com": fill in when it is up. Its links are hidden until
    /// then, and the App Store does not accept the app without the privacy page.
    private static let address: String? = nil
    private static var site: String? {
        #if DEBUG
        if let trial = UserDefaults.standard.string(forKey: "HamyonSite") { return trial }
        #endif
        return address
    }
    /// The name of the channel, without "@": fill in when it is created. Its row in the settings is hidden until then.
    private static let channel: String? = nil
    static var telegram: URL? {
        #if DEBUG
        if let trial = UserDefaults.standard.string(forKey: "HamyonTelegram") { return URL(string: "https://t.me/\(trial)") }
        #endif
        return channel.flatMap { URL(string: "https://t.me/\($0)") }
    }
    static let privacy = page("privacy")
    static let support = page("support")

    private static func page(_ name: String) -> URL? { site.flatMap { URL(string: "\($0)/\(name)") } }
}
