import Foundation
import FerryKit

/// The last reading theme chosen on this device.
///
/// UserDefaults stores the theme identifier and nothing else. A new document copies the
/// identifier when it opens. After the reader picks a theme in that document, the copy stays.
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
