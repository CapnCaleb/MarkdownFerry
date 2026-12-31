import Foundation

/// An id for this Mac app that Reset Pairing does not change, kept in UserDefaults.
///
/// The Mac advertises it, so a device that was paired before a reset can say so instead of listing a stranger.
/// It says nothing about the Mac or the person, and it is not a key.
nonisolated struct InstallIDStore {
    static let storageKey = "installID"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Made the first time it is asked for.
    var id: UUID {
        if let saved = defaults.string(forKey: Self.storageKey).flatMap(UUID.init(uuidString:)) { return saved }
        let created = UUID()
        defaults.set(created.uuidString, forKey: Self.storageKey)
        return created
    }
}
