import Foundation
import Observation
import LocalAuthentication

/// Preferences kept on the device, outside the book.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    /// Show cents: "1 500,50". Off rounds amounts to whole units.
    var showDecimals: Bool { didSet { UserDefaults.standard.set(showDecimals, forKey: "HamyonShowDecimals") } }
    /// The period Statistics and Records open with.
    var statisticsPeriod: PeriodMode { didSet { UserDefaults.standard.set(statisticsPeriod.rawValue, forKey: "HamyonStatsPeriod") } }
    var recordsPeriod: PeriodMode { didSet { UserDefaults.standard.set(recordsPeriod.rawValue, forKey: "HamyonRecordsPeriod") } }
    /// Ask for Face ID, Touch ID or the device passcode when the app opens.
    var requireUnlock: Bool { didSet { UserDefaults.standard.set(requireUnlock, forKey: "HamyonRequireUnlock") } }

    /// The order of the tiles on the Planning tab (raw names of `PlanningSection`); missing ones go last.
    var planningOrder: [String] { didSet { UserDefaults.standard.set(planningOrder, forKey: "HamyonPlanningOrder") } }

    /// The Planning tab shows its sections as a list instead of tiles.
    var planningAsList: Bool { didSet { UserDefaults.standard.set(planningAsList, forKey: "HamyonPlanningList") } }

    /// The expense categories on the Statistics tab as squares instead of a list.
    var spendingAsGrid: Bool { didSet { UserDefaults.standard.set(spendingAsGrid, forKey: "HamyonSpendingGrid") } }

    /// What sits on the three buttons shown by holding the "+" (raw names of `QuickAction`).
    var quickActions: [QuickAction] { didSet { UserDefaults.standard.set(QuickAction.format(quickActions), forKey: "HamyonQuickActions") } }

    /// Names the user gave their own shopping lists, newest first: suggestions for a new one.
    var shoppingNames: [String] { didSet { UserDefaults.standard.set(shoppingNames, forKey: "HamyonShoppingNames") } }

    /// Where «Частые траты» stands among the blocks of Home; -1 when it is taken off.
    var frequentPlace: Int { didSet { UserDefaults.standard.set(frequentPlace, forKey: "HamyonFrequentPlace") } }

    /// Simple or full; those who had the app before the modes stay with the full one.
    var mode: AppMode { didSet { if !Self.inMemory { UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey) } } }
    /// Sections of «Планы» switched on in the simple mode (raw names of `PlanningSection`).
    var simpleSections: [String] { didSet { if !Self.inMemory { UserDefaults.standard.set(simpleSections, forKey: "HamyonSimpleSections") } } }

    private static let modeKey = "HamyonMode"
    /// UI tests neither read nor change the mode chosen on the device: full unless they ask for the simple one.
    private static let inMemory = ProcessInfo.processInfo.arguments.contains("-HamyonInMemory")
    /// What the first launch offers: the mode chosen before (after a reset), else the simple one.
    static var suggestedMode: AppMode { UserDefaults.standard.string(forKey: modeKey).flatMap(AppMode.init) ?? .simple }

    private init() {
        let defaults = UserDefaults.standard
        if Self.inMemory {
            mode = ProcessInfo.processInfo.arguments.contains("-HamyonSimple") ? .simple : .full
            simpleSections = []
        } else {
            mode = defaults.string(forKey: Self.modeKey).flatMap(AppMode.init) ?? .full
            simpleSections = defaults.stringArray(forKey: "HamyonSimpleSections") ?? []
        }
        frequentPlace = defaults.object(forKey: "HamyonFrequentPlace") as? Int ?? 0
        shoppingNames = defaults.stringArray(forKey: "HamyonShoppingNames") ?? []
        quickActions = QuickAction.parse(defaults.string(forKey: "HamyonQuickActions") ?? "")
        spendingAsGrid = defaults.bool(forKey: "HamyonSpendingGrid")
        planningAsList = defaults.bool(forKey: "HamyonPlanningList")
        planningOrder = defaults.stringArray(forKey: "HamyonPlanningOrder") ?? []
        showDecimals = defaults.object(forKey: "HamyonShowDecimals") as? Bool ?? true
        statisticsPeriod = PeriodMode(rawValue: defaults.string(forKey: "HamyonStatsPeriod") ?? "") ?? .month
        recordsPeriod = PeriodMode(rawValue: defaults.string(forKey: "HamyonRecordsPeriod") ?? "") ?? .month
        requireUnlock = defaults.bool(forKey: "HamyonRequireUnlock")
    }

    /// Periods that make sense as a default.
    static let periodChoices: [PeriodMode] = [.week, .month, .year, .all]
}

/// The lock in front of the app. Locked at launch and after the app goes to the background.
@MainActor
@Observable
final class AppLock {
    static let shared = AppLock()

    var locked: Bool { didSet { showCover() } }
    /// The app is in the background (or just back) and hidden behind a plain cover, without asking yet:
    /// nothing shows in the app switcher, and a quick return does not flash the lock.
    var veiled = false { didSet { showCover() } }
    private var asking = false
    /// Shown once after the app opened without a check.
    var notice: String?
    private var noticed = false
    /// When the app was left while it was open; a quick return within `grace` needs no check.
    private var leftOpenAt: Date?

    /// Leaving and coming back within this many seconds does not ask again.
    static let grace: TimeInterval = 15

    static func stillTrusted(leftAt: Date?, now: Date) -> Bool {
        guard let leftAt else { return false }
        let gap = now.timeIntervalSince(leftAt)
        return gap >= 0 && gap < grace
    }

    private init() {
        locked = AppSettings.shared.requireUnlock && !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory")
    }

    /// The passcode was taken off the device: there is nothing to ask for, and the owner must still get in.
    static func nothingToCheck(_ error: NSError?) -> Bool {
        error?.domain == LAErrorDomain && error?.code == LAError.Code.passcodeNotSet.rawValue
    }

    /// What the device can use to unlock: nil when it has no passcode at all.
    static func available() -> String? {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return nil }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "код устройства"
        }
    }

    /// The app stopped being in front: it is covered at once, so nothing shows in the app switcher.
    func lockIfNeeded(now: Date = .now) {
        guard AppSettings.shared.requireUnlock, !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory"), !locked, !veiled else { return }
        leftOpenAt = now
        veiled = true
    }

    /// The app is in front again: open without a check after a short absence, ask otherwise.
    func returned(now: Date = .now) async {
        if veiled {
            let trusted = AppLock.stillTrusted(leftAt: leftOpenAt, now: now)
            leftOpenAt = nil
            if trusted {
                veiled = false
                return
            }
            // Away for too long: the plain cover becomes the lock, without a gap between them.
            locked = true
            veiled = false
        }
        await unlock()
    }

    /// The lock screen sits in a window of its own on iOS, above any open form or sheet.
    func showCover() {
        #if os(iOS)
        LockCover.set(locked || veiled, lock: self)
        #endif
    }

    func unlock() async {
        guard locked, !asking else { return }
        asking = true
        defer { asking = false }
        let context = LAContext()
        var error: NSError?
        if !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error), AppLock.nothingToCheck(error) {
            locked = false
            if !noticed { notice = "На устройстве нет код-пароля, поэтому Hamyon открылся без проверки. Когда код появится, вход снова будет защищён." }
            noticed = true
            return
        }
        do {
            if try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Открыть Hamyon") { locked = false }
        } catch {
            // Stays locked; the lock screen has a button to try again.
        }
    }
}
