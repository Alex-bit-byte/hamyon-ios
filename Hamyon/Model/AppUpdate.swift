import Foundation
import StoreKit

/// A version number by its parts, so that 1.10 is newer than 1.9 and the same as 1.10.0.
nonisolated struct AppVersion: Comparable {
    let parts: [Int]

    /// Nil when this is not a number of a version.
    init?(_ text: String) {
        var parts: [Int] = []
        for part in text.split(separator: ".", omittingEmptySubsequences: false) {
            guard let number = Int(part), number >= 0 else { return nil }
            parts.append(number)
        }
        while parts.count > 1, parts.last == 0 { parts.removeLast() }
        self.parts = parts
    }

    static func < (one: AppVersion, two: AppVersion) -> Bool { one.parts.lexicographicallyPrecedes(two.parts) }

    static var current: AppVersion? {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
    }

    static var system: AppVersion? {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        return AppVersion("\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)")
    }
}

/// The version that stands in the App Store now.
struct AppRelease: Codable, Equatable {
    let version: String
    let minimumSystem: String
    let page: URL
    let notes: String

    /// The page with the form for stars and a review already open.
    var reviewPage: URL { page.appending(queryItems: [URLQueryItem(name: "action", value: "write-review")]) }

    /// Nil when this is not the answer expected, or the app is not in the store of this country.
    static func parse(_ data: Data) -> AppRelease? {
        struct Answer: Decodable {
            struct App: Decodable {
                let version: String
                let minimumOsVersion: String
                let trackViewUrl: URL
                let releaseNotes: String?
            }
            let results: [App]
        }
        guard let app = try? JSONDecoder().decode(Answer.self, from: data).results.first,
              app.trackViewUrl.scheme == "https", app.trackViewUrl.host() == "apps.apple.com" else { return nil }
        return AppRelease(version: app.version, minimumSystem: app.minimumOsVersion, page: app.trackViewUrl,
                          notes: (app.releaseNotes ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func isNewer(than current: AppVersion?, on system: AppVersion?) -> Bool {
        guard let new = AppVersion(version), let needed = AppVersion(minimumSystem), let current, let system else { return false }
        return new > current && needed <= system
    }

    /// Asks the open catalogue of the App Store. Only the name of the app and the country are in the request.
    static func fetch() async -> AppRelease? {
        guard let id = Bundle.main.bundleIdentifier, var address = URLComponents(string: "https://itunes.apple.com/lookup") else { return nil }
        address.queryItems = [URLQueryItem(name: "bundleId", value: id)]
        // The store tells its country in three letters, the catalogue wants two. Without a country it looks in the USA.
        let store = await Storefront.current.flatMap { Locale(identifier: "und_\($0.countryCode)").region }
        if let country = (store ?? Locale.current.region)?.identifier, country.count == 2 {
            address.queryItems?.append(URLQueryItem(name: "country", value: country))
        }
        guard let url = address.url else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_000_000 else { return nil }
        return parse(data)
    }
}

/// Tells that the App Store has a newer version, and once after an update what is new in it.
/// The installing is done by the App Store alone: an app may not replace itself.
@Observable
final class AppUpdate {
    static let shared = AppUpdate()

    private var found: AppRelease?
    private var hidden: String?
    /// What to show in the window after an update; empty when there is nothing.
    private(set) var news: [NewsItem] = []

    private let defaults: UserDefaults
    private let current: AppVersion?
    private let system: AppVersion?
    private let allowed: Bool
    private var checking = false

    private static let foundKey = "HamyonUpdateFound"
    private static let checkedKey = "HamyonUpdateChecked"
    private static let hiddenKey = "HamyonUpdateHidden"
    private static let lastKey = "HamyonLastVersion"

    init(defaults: UserDefaults = .standard, current: AppVersion? = .current, system: AppVersion? = .system,
         allowed: Bool = !LaunchArguments.contains("-HamyonInMemory")) {
        self.defaults = defaults
        self.current = current
        self.system = system
        self.allowed = allowed
        hidden = defaults.string(forKey: Self.hiddenKey)
        found = defaults.data(forKey: Self.foundKey).flatMap { try? JSONDecoder().decode(AppRelease.self, from: $0) }
        #if DEBUG
        if LaunchArguments.contains("-HamyonUpdate") {
            hidden = nil
            found = AppRelease(version: "99.0", minimumSystem: "1.0", page: URL(string: "https://apps.apple.com")!,
                               notes: "Здесь будет текст «Что нового» со страницы приложения в App Store.")
        }
        if LaunchArguments.contains("-HamyonNews") { news = NewsItem.releases.first?.items ?? [] }
        #endif
    }

    /// The newer version that this device can take, nil when the app is up to date.
    var release: AppRelease? { found.flatMap { $0.isNewer(than: current, on: system) ? $0 : nil } }

    /// Where to leave stars. Asks the catalogue when the page is not known yet; nil while the app is not in the store.
    func reviewPage(fetch: () async -> AppRelease? = AppRelease.fetch) async -> URL? {
        if let found { return found.reviewPage }
        return await fetch()?.reviewPage
    }

    /// The same for the card on Home: nil once the card of this version was closed.
    var offered: AppRelease? { release.flatMap { $0.version == hidden ? nil : $0 } }

    func hideOffer() {
        hidden = release?.version
        if allowed { defaults.set(hidden, forKey: Self.hiddenKey) }
    }

    /// Once a day. A failed check is not counted: the next return to the app tries again.
    /// Not on the Mac: the catalogue answers with the numbers of the iPhone app.
    func check(now: Date = .now, fetch: () async -> AppRelease? = AppRelease.fetch) async {
        #if os(iOS)
        guard allowed, !checking else { return }
        if let last = defaults.object(forKey: Self.checkedKey) as? Date, (0..<24 * 3600).contains(now.timeIntervalSince(last)) { return }
        checking = true
        defer { checking = false }
        guard let new = await fetch() else { return }
        found = new
        defaults.set(try? JSONEncoder().encode(new), forKey: Self.foundKey)
        defaults.set(now, forKey: Self.checkedKey)
        #endif
    }

    /// At launch. A new user has nothing to compare with, so the news are only for those who already kept a book.
    func settle(isSetUp: Bool) {
        guard allowed, let current else { return }
        let last = defaults.string(forKey: Self.lastKey).flatMap(AppVersion.init)
        if last == nil, !isSetUp { newsShown() } else if last != current { news = NewsItem.since(last, upTo: current) }
        if news.isEmpty { newsShown() }
    }

    /// The window has been shown: it does not come again for this version.
    func newsShown() {
        news = []
        guard allowed, let current else { return }
        defaults.set(current.parts.map(String.init).joined(separator: "."), forKey: Self.lastKey)
    }
}

/// One line of the window «Что нового».
struct NewsItem: Identifiable {
    let icon: String
    let color: Int
    let title: String
    let text: String

    var id: String { title }

    /// The newest version is on top. With every release add it here; a version with nothing to tell is left out,
    /// and no window comes after it. Computed, so that the words follow the language.
    static var releases: [(version: String, items: [NewsItem])] {
        [
            ("1.10.1", [
                NewsItem(icon: "globe", color: 4, title: tr("Английский язык"), text: tr("Меняется сразу: «Настройки → Язык».")),
                NewsItem(icon: "bolt.fill", color: 8, title: tr("Частые траты"), text: tr("Удержите плитку, чтобы записать другую сумму.")),
                NewsItem(icon: "chart.line.uptrend.xyaxis", color: 2, title: tr("Графики на главной"), text: tr("Листаются вбок: баланс, прогноз, траты по дням.")),
                NewsItem(icon: "checkmark.shield.fill", color: 0, title: tr("Ничего не потеряется"), text: tr("Приложение спросит, прежде чем закрыть форму с введённым."))
            ])
        ]
    }

    /// What came after `last` (nil is a version before this window existed) up to the version running now.
    static func since(_ last: AppVersion?, upTo current: AppVersion) -> [NewsItem] {
        releases.filter { release in
            guard let version = AppVersion(release.version) else { return false }
            return version <= current && last.map { version > $0 } ?? true
        }.flatMap(\.items)
    }
}
