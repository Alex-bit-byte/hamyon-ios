import Foundation
import Observation

/// What the subscription "Hamyon Плюс" opens. The screens ask `Entitlements` whether something is allowed,
/// never whether the subscription is bought, so the rules live in one place.
enum PlusFeature: String, Identifiable {
    case accounts, budgets, payments, goals, debts, loans
    case subcategories, theme, charts, overview, amountSearch, photos, csv, smartBudget

    var id: String { rawValue }

    var title: String {
        switch self {
        case .accounts: tr("Больше счетов")
        case .budgets: tr("Больше бюджетов")
        case .payments: tr("Больше плановых платежей")
        case .goals: tr("Больше целей")
        case .debts: tr("Больше долгов")
        case .loans: tr("Больше кредитов")
        case .subcategories: tr("Подкатегории")
        case .theme: tr("Цвета и чёрный режим")
        case .charts: tr("Графики")
        case .overview: tr("Обзор года")
        case .amountSearch: tr("Поиск по сумме")
        case .photos: tr("Больше места для фото")
        case .csv: tr("Выгрузка в CSV")
        case .smartBudget: tr("Бюджет по моим тратам")
        }
    }

    var icon: String {
        switch self {
        case .accounts: "wallet.bifold.fill"
        case .budgets: "gauge.with.dots.needle.33percent"
        case .payments: "calendar.badge.clock"
        case .goals: "flag.fill"
        case .debts: "person.2.fill"
        case .loans: "percent"
        case .subcategories: "square.grid.2x2.fill"
        case .theme: "paintpalette.fill"
        case .charts: "chart.pie.fill"
        case .overview: "calendar"
        case .amountSearch: "magnifyingglass"
        case .photos: "photo.on.rectangle"
        case .csv: "tablecells"
        case .smartBudget: "wand.and.stars"
        }
    }

    /// The free limit for features counted in pieces.
    var freeLimit: Int? {
        switch self {
        case .accounts: 3
        case .budgets: 3
        case .payments: 3
        case .goals: 1
        case .debts: 3
        case .loans: 1
        default: nil
        }
    }

    /// One line for the paywall: what is free and what the subscription changes.
    var message: String {
        if let limit = freeLimit {
            return tr("Без подписки можно держать до \(limit). С подпиской — без ограничений.")
        }
        switch self {
        case .subcategories: return tr("Подкатегории можно создавать в настройках, а выбирать их в записях — по подписке. Уже выбранные остаются.")
        case .theme: return tr("Без подписки доступны бирюзовый цвет и режимы «Система», «Светлый», «Тёмный».")
        case .charts: return tr("Диаграмма по категориям за текущий месяц бесплатная. Другие периоды и график в отчёте открываются по подписке.")
        case .overview: return tr("Обзор года открывается по подписке.")
        case .amountSearch: return tr("Поиск по тексту бесплатный, поиск по сумме — по подписке.")
        case .photos: return tr("Без подписки на фото отведено \(Entitlements.freePhotoBytes / 1_048_576) МБ, с подпиской — \(PhotoStore.maxTotalBytes / 1_048_576) МБ.")
        case .csv: return tr("Выгрузка записей в таблицу CSV доступна по подписке.")
        case .smartBudget: return tr("Приложение само предложит лимиты по вашим тратам за последние месяцы. Подсказка в форме бюджета бесплатна.")
        default: return ""
        }
    }
}

@Observable
final class Entitlements {
    static let shared = Entitlements()

    /// Free room for photos; the subscription raises it to `PhotoStore.maxTotalBytes`.
    static let freePhotoBytes = 20 * 1_048_576

    private static let debugKey = "HamyonDebugPlus"
    private static let boughtKey = "HamyonPlusBought"

    /// The subscription in the App Store is paid for. Set by `PlusShop`; the last answer is kept,
    /// so at launch the paid theme does not wait for the App Store.
    private(set) var bought = false

    /// Switched on by hand to look at the app with the subscription (Debug builds) and in tests.
    var debugPlus: Bool {
        didSet { UserDefaults.standard.set(debugPlus, forKey: Self.debugKey) }
    }

    var isPlus: Bool { bought || debugPlus }

    init(isPlus: Bool = false) {
        debugPlus = isPlus
    }

    private convenience init() {
        #if DEBUG
        if LaunchArguments.contains("-HamyonPro") {
            self.init(isPlus: true)
        } else if LaunchArguments.contains("-HamyonFree") {
            self.init(isPlus: false)
        } else {
            self.init(isPlus: UserDefaults.standard.bool(forKey: Self.debugKey))
        }
        #else
        self.init(isPlus: false)
        #endif
        bought = UserDefaults.standard.savedBool(forKey: Self.boughtKey)
    }

    func setBought(_ value: Bool) {
        if bought != value { bought = value }
        if self === Entitlements.shared { UserDefaults.standard.set(value, forKey: Self.boughtKey) }
    }

    /// How many of this kind count against the free limit. Archived accounts, finished payments,
    /// reached goals, closed debts and paid-off loans do not.
    func count(_ feature: PlusFeature, in book: Book) -> Int {
        switch feature {
        case .accounts: book.accounts.filter { !$0.archived }.count
        case .budgets: book.budgets.count
        case .payments: book.planned.filter { book.nextDate(of: $0) != nil }.count
        case .goals: book.goals.filter { $0.state != .reached }.count
        case .debts: book.debts.filter { $0.state == .active }.count
        case .loans: book.allLoans.filter { book.summary(of: $0).remaining > 0 }.count
        default: 0
        }
    }

    /// Whether one more of this kind may be created. Only creating is limited: what exists stays.
    func canAdd(_ feature: PlusFeature, to book: Book) -> Bool {
        if isPlus { return true }
        guard let limit = feature.freeLimit else { return false }
        return count(feature, in: book) < limit
    }

    /// Runs `action` when allowed, otherwise asks for the paywall.
    func attempt(_ feature: PlusFeature, in book: Book, paywall: (PlusFeature?) -> Void, _ action: () -> Void) {
        if canAdd(feature, to: book) { action() } else { paywall(feature) }
    }

    /// How much the photos may take now.
    var photoLimitBytes: Int { isPlus ? PhotoStore.maxTotalBytes : Self.freePhotoBytes }

    /// The chart by category: this month is free, other periods come with the subscription.
    func allowsCategoryChart(_ period: Period, now: Date = .now) -> Bool {
        isPlus || (period.mode == .month && period.range.contains(now))
    }

    /// Months side by side are the paid overview in small.
    func allows(chart: HomeChart) -> Bool { isPlus || chart != .months }

    static let freeColor = ThemeColor.teal

    func allows(color: ThemeColor) -> Bool { isPlus || color == Self.freeColor }
    func allows(appearance: AppearanceMode) -> Bool { isPlus || appearance != .black }
}
