import Foundation

/// When to ask for stars in the App Store. Not a newcomer and not in the middle of something: after a saved record,
/// once the app has been of use for a while. The window itself is Apple's, and Apple shows it three times a year at most.
struct ReviewMoment {
    static let shared = ReviewMoment()

    static let days = 5
    static let records = 10
    static let pause = 120

    private let defaults: UserDefaults
    private let version: String
    private let allowed: Bool

    private static let sinceKey = "HamyonReviewSince"
    private static let countKey = "HamyonReviewRecords"
    private static let askedKey = "HamyonReviewAsked"
    private static let versionKey = "HamyonReviewVersion"

    init(defaults: UserDefaults = .standard,
         version: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
         allowed: Bool = !LaunchArguments.contains("-HamyonInMemory")) {
        self.defaults = defaults
        self.version = version
        self.allowed = allowed
    }

    /// A new record has been saved by hand.
    func recorded(now: Date = .now) {
        guard allowed else { return }
        if defaults.object(forKey: Self.sinceKey) == nil { defaults.set(now, forKey: Self.sinceKey) }
        defaults.set(defaults.integer(forKey: Self.countKey) + 1, forKey: Self.countKey)
    }

    func isDue(now: Date = .now) -> Bool {
        if LaunchArguments.contains("-HamyonReview") { return true }
        guard allowed, defaults.integer(forKey: Self.countKey) >= Self.records,
              let since = defaults.object(forKey: Self.sinceKey) as? Date, Self.passed(Self.days, since: since, now) else { return false }
        guard let asked = defaults.object(forKey: Self.askedKey) as? Date else { return true }
        return Self.passed(Self.pause, since: asked, now) && defaults.string(forKey: Self.versionKey) != version
    }

    func asked(now: Date = .now) {
        guard allowed else { return }
        defaults.set(now, forKey: Self.askedKey)
        defaults.set(version, forKey: Self.versionKey)
    }

    private static func passed(_ days: Int, since date: Date, _ now: Date) -> Bool {
        AppCalendar.current.date(byAdding: .day, value: days, to: date).map { now >= $0 } ?? false
    }
}
