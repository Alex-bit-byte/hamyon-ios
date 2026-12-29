import Foundation
import Observation

/// The languages of the interface. The raw value is the folder of the translation in the app.
nonisolated enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case ru, en

    var id: String { rawValue }

    /// The language's own name: the list is read by those who do not know the current one.
    var title: String {
        switch self {
        case .ru: "Русский"
        case .en: "English"
        }
    }

    /// Dates and short numbers. English takes a region with a comma before the cents and the day before the month:
    /// amounts are typed and shown with a comma in every language.
    var locale: Locale {
        switch self {
        case .ru: Locale(identifier: "ru_RU")
        case .en: Locale(identifier: "en_SE")
        }
    }

    /// The first of the wished languages the app speaks; English for those it does not know at all.
    static func best(of wished: [String]) -> AppLanguage {
        for tag in wished {
            if let code = Locale(identifier: tag).language.languageCode?.identifier, let found = AppLanguage(rawValue: code) { return found }
        }
        return .en
    }
}

/// The language in use. Changing it redraws the open screens at once: whoever calls `tr` or reads `locale` in a view's body follows it.
/// The choice is kept where the system keeps its own per-app language, so the page of the app in iOS Settings shows the same one.
@Observable
nonisolated final class Language: @unchecked Sendable {
    static let shared = Language()
    private static let key = "AppleLanguages"

    /// Written on the main thread only, by `choose`; read from anywhere under the lock.
    @ObservationIgnored private var stored: (language: AppLanguage, bundle: Bundle)
    @ObservationIgnored private let lock = NSLock()

    private init() {
        let language = AppLanguage.best(of: UserDefaults.standard.stringArray(forKey: Self.key) ?? Locale.preferredLanguages)
        stored = (language, Self.bundle(of: language))
    }

    private static func bundle(of language: AppLanguage) -> Bundle {
        Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }

    private var state: (language: AppLanguage, bundle: Bundle) {
        access(keyPath: \.current)
        return lock.withLock { stored }
    }

    var current: AppLanguage { state.language }
    var bundle: Bundle { state.bundle }
    var locale: Locale { current.locale }

    /// A text whose key is known only at run time, such as the name of a starting category.
    func text(_ key: String) -> String { bundle.localizedString(forKey: key, value: key, table: nil) }

    /// How `key` reads in every language of the app.
    fileprivate static func spellings(_ key: String) -> Set<String> {
        Set([key] + AppLanguage.allCases.map { bundle(of: $0).localizedString(forKey: key, value: key, table: nil) })
    }

    /// Shows the app in `language`, now and at the next launches.
    @MainActor func choose(_ language: AppLanguage) {
        UserDefaults.standard.set([language.rawValue], forKey: Self.key)
        use(language)
    }

    /// Shows the texts in `language` without keeping the choice: the widgets take the app's language this way.
    func use(_ language: AppLanguage) {
        guard language != lock.withLock({ stored.language }) else { return }
        let bundle = Self.bundle(of: language)
        withMutation(keyPath: \.current) { lock.withLock { stored = (language, bundle) } }
    }

    /// Before the choice of a language the app was Russian on every phone. Those who already use it stay with Russian.
    @MainActor func keepRussianForOldUsers(isSetUp: Bool) {
        let mark = "HamyonLanguageAsked"
        guard !UserDefaults.standard.bool(forKey: mark) else { return }
        UserDefaults.standard.set(true, forKey: mark)
        let chosen = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0)?[Self.key] } != nil
        if isSetUp, !chosen { choose(.ru) }
    }
}

/// A text of the interface in the chosen language. The Russian text is the key; the translations are in `Localizable.xcstrings`.
/// Literals given straight to `Text`, `Button` and the like are translated by SwiftUI itself.
nonisolated func tr(_ key: String.LocalizationValue) -> String {
    let language = Language.shared
    return String(localized: key, bundle: language.bundle, locale: language.locale)
}

/// The same name in every language: what the app wrote into the book stays recognised after the language is changed.
nonisolated func spellings(_ key: String) -> Set<String> { Language.spellings(key) }
