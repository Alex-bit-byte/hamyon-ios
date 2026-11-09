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

    private init() {
        let defaults = UserDefaults.standard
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

    var locked: Bool
    private var asking = false

    private init() {
        locked = AppSettings.shared.requireUnlock && !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory")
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

    func lockIfNeeded() {
        if AppSettings.shared.requireUnlock, !ProcessInfo.processInfo.arguments.contains("-HamyonInMemory") { locked = true }
    }

    func unlock() async {
        guard locked, !asking else { return }
        asking = true
        defer { asking = false }
        let context = LAContext()
        do {
            if try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Открыть Hamyon") { locked = false }
        } catch {
            // Stays locked; the lock screen has a button to try again.
        }
    }
}
