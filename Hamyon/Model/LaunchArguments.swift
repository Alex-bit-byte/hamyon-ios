import Foundation

/// The launch arguments of docs/development.md. They are for tests and demos: a release build answers to none of them.
enum LaunchArguments {
    static func contains(_ name: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(name)
        #else
        false
        #endif
    }
}

extension UserDefaults {
    /// What is really saved. `bool(forKey:)` believes the launch arguments first, so `-HamyonRequireUnlock NO` would open
    /// the lock of a release build.
    func savedBool(forKey key: String) -> Bool {
        #if DEBUG
        bool(forKey: key)
        #else
        Bundle.main.bundleIdentifier.flatMap { persistentDomain(forName: $0)?[key] as? Bool } ?? false
        #endif
    }
}
