import Foundation
import FerryKit

/// The last reading theme chosen on this device.
///
/// UserDefaults stores the theme identifier and nothing else. An open window copies the
/// identifier when it is created and does not read this again.
nonisolated struct ReadingThemePreference {
    static let storageKey = "readingTheme"
    static let standard = ReadingThemePreference(defaults: .standard)

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var identifier: ReadingTheme {
        get {
            guard let raw = defaults.string(forKey: Self.storageKey) else {
                return .automatic
            }
            return ReadingTheme(rawValue: raw) ?? .automatic
        }
        nonmutating set {
            defaults.set(newValue.rawValue, forKey: Self.storageKey)
        }
    }
}
