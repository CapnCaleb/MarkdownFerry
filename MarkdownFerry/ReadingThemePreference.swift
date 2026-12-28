import Foundation
import FerryKit

/// The last reading theme chosen on this device.
///
/// UserDefaults stores the theme identifier and nothing else. A document copies the
/// identifier once, when it opens, and does not read it again.
nonisolated struct ReadingThemePreference {
    static let storageKey = "readingTheme"
    /// The app's defaults, read when a document opens. Not captured at process start.
    static var standard: ReadingThemePreference { ReadingThemePreference(defaults: .standard) }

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
