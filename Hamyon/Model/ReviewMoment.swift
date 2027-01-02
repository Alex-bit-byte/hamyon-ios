import Foundation

/// When to ask for stars in the App Store. Not in the middle of something: after a saved record, the third one at
/// the earliest, on the first day too (the user's choice). The window itself is Apple's, and Apple shows it three times a year at most.
struct ReviewMoment {
    static let shared = ReviewMoment()

    static let records = 3
    static let pause = 120

    private let defaults: UserDefaults
    private let version: String
    private let allowed: Bool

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
    func recorded() {
        guard allowed else { return }
        defaults.set(defaults.integer(forKey: Self.countKey) + 1, forKey: Self.countKey)
    }

    func isDue(now: Date = .now) -> Bool {
        if LaunchArguments.contains("-HamyonReview") { return true }
        guard allowed, defaults.integer(forKey: Self.countKey) >= Self.records else { return false }
        guard let asked = defaults.object(forKey: Self.askedKey) as? Date else { return true }
        guard let next = AppCalendar.current.date(byAdding: .day, value: Self.pause, to: asked) else { return false }
        return now >= next && defaults.string(forKey: Self.versionKey) != version
    }

    func asked(now: Date = .now) {
        guard allowed else { return }
        defaults.set(now, forKey: Self.askedKey)
        defaults.set(version, forKey: Self.versionKey)
    }
}
