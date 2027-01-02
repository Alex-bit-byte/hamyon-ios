import Foundation
import Observation

/// The guide comes in parts: each main screen has its own, shown the first time it is opened.
nonisolated enum GuideTour: String, CaseIterable {
    case home, records, statistics, plans

    /// The screen where the part begins.
    var place: GuidePlace {
        switch self {
        case .home: .home
        case .records: .records
        case .statistics: .statistics
        case .plans: .plans
        }
    }

    var steps: [GuideStep] { GuideStep.allCases.filter { $0.tour == self } }

    /// Time to look around first.
    var delay: Duration { self == .home ? .seconds(3) : .seconds(2) }
}

/// The screens the guide knows: the first screens of the tabs, and one inside the plans.
nonisolated enum GuidePlace {
    case home, records, statistics, plans, budgets
}

nonisolated enum GuideStep: CaseIterable {
    /// There is a cash account already.
    case cash
    /// Make one more.
    case account
    /// The cash account starts at zero: ask what is really there.
    case balance
    /// The charts at the top are turned sideways.
    case carousel
    /// Pulling Home down opens a new record.
    case pull
    /// Holding the "+": nothing on screen tells about it.
    case hold
    /// The button at the end of Home.
    case setup
    case toRecords
    case calendar, days, toStatistics
    /// Each page of the statistics is opened and told about.
    case balancePage, spendingPage, flowPage, reportPage, period, toPlans
    /// All the tiles of the plans at once, then the way into the budgets and the pull there.
    case sections, openBudgets, sectionPull

    /// The pull works only inside a section, so that step is shown there.
    var place: GuidePlace { self == .sectionPull ? .budgets : tour.place }

    /// The part this step leads to, by its tab.
    var leadsTo: GuideTour? {
        switch self {
        case .toRecords: .records
        case .toStatistics: .statistics
        case .toPlans: .plans
        default: nil
        }
    }

    var tour: GuideTour {
        switch self {
        case .cash, .account, .balance, .carousel, .pull, .hold, .setup, .toRecords: .home
        case .calendar, .days, .toStatistics: .records
        case .balancePage, .spendingPage, .flowPage, .reportPage, .period, .toPlans: .statistics
        case .sections, .openBudgets, .sectionPull: .plans
        }
    }
}

/// Notes shown once, when what they are about has appeared.
enum GuideTip: String, CaseIterable {
    case records, frequent, planned, backup

    var title: String {
        switch self {
        case .records: tr("Удержите запись, чтобы изменить")
        case .frequent: tr("Плитка с суммой пишет трату сразу")
        case .planned: tr("В день платежа нажмите «Записать»")
        case .backup: CloudSync.shared.isOn ? tr("Сохраните копию данных") : tr("Данные только на этом устройстве")
        }
    }

    var text: String {
        switch self {
        case .records: tr("Смахните влево, чтобы удалить")
        case .frequent: tr("Удержите, чтобы сменить сумму")
        case .planned: tr("Или включите «Записывать самому»")
        case .backup: tr("Копия: «Настройки → Данные»")
        }
    }

    var icon: String {
        switch self {
        case .records: "hand.tap.fill"
        case .frequent: "bolt.fill"
        case .planned: "calendar.badge.clock"
        case .backup: "externaldrive.fill"
        }
    }

    /// The tip waits until the guide of its screen is over.
    var tour: GuideTour {
        switch self {
        case .records: .records
        case .frequent, .backup: .home
        case .planned: .plans
        }
    }

    /// Enough records that losing them would hurt.
    static let recordsForBackup = 20
}

/// Where the user is in the guide. Kept on the device, outside the book.
/// Only a new user gets it: those who had the app before, or came with a backup, know their way.
@Observable
final class Guide {
    static let shared = Guide()

    /// Known screens with nothing opened over them. A tab left behind may be built anew out of sight,
    /// so which of them the user sees is for the open tab to say.
    private var places: [GuidePlace: UUID] = [:]
    private(set) var step: GuideStep?
    /// The steps of the part being shown, without those that make no sense here.
    private(set) var steps: [GuideStep] = []
    /// Parts still to be shown.
    private(set) var pending: Set<GuideTour>
    /// Tips still to be shown.
    private(set) var tips: Set<GuideTip>
    /// Asked for from the settings: comes at once.
    @ObservationIgnored private(set) var hurried = false
    /// The demo data are still to be offered, once the guide is over.
    private var demoWaits = false
    @ObservationIgnored private let defaults: UserDefaults

    private static let toursKey = "HamyonGuideTours"
    private static let tipsKey = "HamyonGuideTips"
    private static let demoKey = "HamyonGuideDemo"

    /// UI tests work on data in memory and must not find the guide in their way.
    static var allowed: Bool {
        return !LaunchArguments.contains("-HamyonInMemory") || LaunchArguments.contains("-HamyonGuide")
    }

    init(defaults: UserDefaults = .standard, allowed: Bool = Guide.allowed, forced: Bool = LaunchArguments.contains("-HamyonGuide")) {
        self.defaults = defaults
        // A part closed in the middle begins again next time.
        pending = !allowed ? [] : forced ? Set(GuideTour.allCases)
            : Set((defaults.stringArray(forKey: Self.toursKey) ?? []).compactMap(GuideTour.init))
        tips = !allowed ? [] : forced ? Set(GuideTip.allCases)
            : Set((defaults.stringArray(forKey: Self.tipsKey) ?? []).compactMap(GuideTip.init))
        demoWaits = allowed && (forced || defaults.bool(forKey: Self.demoKey))
    }

    /// Every part is to be shown, each on its screen.
    func begin(hurried: Bool = false) {
        step = nil
        pending = Set(GuideTour.allCases)
        tips = Set(GuideTip.allCases)
        self.hurried = hurried
        // Asked for again from the settings: the user has data of their own by now.
        if !hurried { demoWaits = true }
        save()
    }

    func start(_ tour: GuideTour, skipping: Set<GuideStep> = []) {
        guard pending.contains(tour) else { return }
        hurried = false
        steps = tour.steps.filter { !skipping.contains($0) }
        step = steps.first
        if step == nil { pending.remove(tour); save() }
    }

    func next() {
        guard let step, let index = steps.firstIndex(of: step) else { return }
        if index + 1 < steps.count { self.step = steps[index + 1]; return }
        self.step = nil
        pending.remove(step.tour)
        save()
    }

    /// No more guides on any screen; the tips still come, each in its time.
    func skipAll() {
        step = nil
        pending = []
        save()
    }

    /// The guide was walked through or skipped: time to offer the demo data.
    var offersDemo: Bool { demoWaits && step == nil && pending.isEmpty }

    /// Offered once, whatever the answer.
    func demoOffered() {
        demoWaits = false
        save()
    }

    func due(_ tip: GuideTip) -> Bool { tips.contains(tip) && step == nil && !pending.contains(tip.tour) }

    func dismiss(_ tip: GuideTip) {
        tips.remove(tip)
        save()
    }

    /// Everything was erased: the guide waits for a new start.
    func reset() {
        step = nil
        pending = []
        tips = []
        demoWaits = false
        save()
    }

    /// A tab built anew appears before its old self goes, hence the token.
    func appeared(_ place: GuidePlace, token: UUID) { places[place] = token }
    func disappeared(_ place: GuidePlace, token: UUID) {
        guard places[place] == token else { return }
        places[place] = nil
        // Left without the pull: the part is over, or it would hang unseen.
        if place == .budgets { pulledInside() }
    }
    func isShown(_ place: GuidePlace) -> Bool { places[place] != nil }

    /// The pull inside a section is done.
    func pulledInside() { if step == .sectionPull { next() } }

    private func save() {
        defaults.set(pending.map(\.rawValue).sorted(), forKey: Self.toursKey)
        defaults.set(tips.map(\.rawValue).sorted(), forKey: Self.tipsKey)
        defaults.set(demoWaits, forKey: Self.demoKey)
    }
}
