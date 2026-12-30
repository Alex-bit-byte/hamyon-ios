import Foundation
import Observation
import StoreKit

/// Buying «Hamyon Плюс» in the App Store. The App Store itself remembers who has paid: this class asks it
/// and passes the answer to `Entitlements`. The screens keep asking `Entitlements`, not this class.
@Observable
final class PlusShop {
    static let shared = PlusShop()

    static let monthID = "com.azizov.hamyon.plus.month"
    static let yearID = "com.azizov.hamyon.plus.year"
    static let productIDs = [yearID, monthID]

    /// The subscription that is on now.
    struct Plan: Equatable {
        let productID: String
        /// The day it renews or ends.
        let until: Date?
        let renews: Bool
        /// The free month is running: nothing has been paid yet.
        let isTrial: Bool
        /// What will be charged for at the end of the term: another one than now after a change of the term.
        let nextID: String
    }

    enum Prices { case loading, ready, failed }

    /// The year first, then the month.
    private(set) var products: [Product] = []
    private(set) var prices = Prices.loading
    private(set) var plan: Plan?
    /// The products that start with a free month for this Apple account. The App Store gives it once.
    private(set) var trialIDs: Set<String> = []
    /// Something to tell the user after a purchase or a restore.
    var message: String?

    private let entitlements: Entitlements
    private var listener: Task<Void, Never>?
    private var statusListener: Task<Void, Never>?

    init(entitlements: Entitlements = .shared) {
        self.entitlements = entitlements
    }

    /// Called once at launch: checks the subscription and follows its renewals, refunds and purchases made elsewhere.
    func start() {
        guard listener == nil else { return }
        #if DEBUG
        // Logic tests run inside the app and open their own App Store session: it must be the first to touch StoreKit.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        #endif
        listener = Task {
            await refresh()
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await refresh()
            }
        }
        // Turning the renewal off is not a transaction: it comes only here.
        statusListener = Task {
            for await _ in Product.SubscriptionInfo.Status.updates { await refresh() }
        }
    }

    /// The app is in front again: the subscription may have ended, or been bought on another device, meanwhile.
    func recheck() async {
        if listener != nil { await refresh() }
    }

    /// Asks the App Store what is paid for. Works offline too: StoreKit keeps the last answer on the device.
    func refresh() async {
        var current: Transaction?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, Self.productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil, !transaction.isUpgraded else { continue }
            if let known = current, (known.expirationDate ?? .distantPast) >= (transaction.expirationDate ?? .distantPast) { continue }
            current = transaction
        }
        if let current {
            let renewal = await renewal(of: current)
            plan = Plan(productID: current.productID, until: current.expirationDate, renews: renewal?.willAutoRenew ?? true,
                        isTrial: current.offer?.type == .introductory && current.offer?.paymentMode == .freeTrial,
                        nextID: renewal?.autoRenewPreference ?? current.productID)
        } else {
            plan = nil
        }
        entitlements.setBought(plan != nil)
        await checkTrial()
    }

    private func renewal(of transaction: Transaction) async -> Product.SubscriptionInfo.RenewalInfo? {
        guard let group = transaction.subscriptionGroupID,
              let statuses = try? await Product.SubscriptionInfo.status(for: group) else { return nil }
        for status in statuses {
            if case .verified(let info) = status.renewalInfo, info.currentProductID == transaction.productID { return info }
        }
        return nil
    }

    private func checkTrial() async {
        let offered = products.filter { Self.isFreeMonth($0.subscription?.introductoryOffer) }
        guard let subscription = offered.first?.subscription else { return trialIDs = [] }
        trialIDs = await subscription.isEligibleForIntroOffer ? Set(offered.map(\.id)) : []
    }

    /// The screen promises a month, so an offer of another length in App Store Connect is not announced.
    private static func isFreeMonth(_ offer: Product.SubscriptionOffer?) -> Bool {
        guard let offer else { return false }
        return offer.paymentMode == .freeTrial && offer.periodCount == 1 && offer.period.unit == .month && offer.period.value == 1
    }

    func loadPrices() async {
        guard products.isEmpty else { return }
        prices = .loading
        do {
            let found = try await Product.products(for: Self.productIDs)
            products = found.sorted { $0.price > $1.price }
            await checkTrial()
            prices = products.isEmpty ? .failed : .ready
        } catch {
            prices = .failed
        }
    }

    /// What came out of the App Store's purchase window. True when the subscription is on.
    @discardableResult
    func finish(_ result: Product.PurchaseResult) async -> Bool {
        switch result {
        case .success(.verified(let transaction)):
            await transaction.finish()
            await refresh()
            return plan != nil
        case .success(.unverified):
            message = tr("App Store не подтвердил покупку. Попробуйте «Восстановить покупки».")
        case .pending:
            message = tr("Покупка ждёт подтверждения. Плюс включится сам, когда её одобрят.")
        case .userCancelled:
            break
        @unknown default:
            break
        }
        return false
    }

    func purchaseFailed(_ error: Error) {
        if case StoreKitError.userCancelled = error { return }
        message = tr("Не удалось оформить подписку. Проверьте интернет и попробуйте ещё раз.")
    }

    /// For a new device or after reinstalling.
    func restore() async {
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            message = tr("Не удалось связаться с App Store. Попробуйте позже.")
            return
        }
        await refresh()
        message = plan == nil ? tr("Действующей подписки не нашлось. Проверьте, что вошли в тот же аккаунт Apple.") : tr("Плюс снова включён.")
    }

    /// How much cheaper a year is than twelve months, in whole percent.
    static func yearSaving(year: Decimal, month: Decimal) -> Int? {
        let full = month * 12
        guard year > 0, full > year else { return nil }
        let share = NSDecimalNumber(decimal: (full - year) / full * 100).doubleValue
        return share < 1 ? nil : Int(share)
    }
}
