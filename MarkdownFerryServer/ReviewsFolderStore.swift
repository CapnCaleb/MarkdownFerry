import Foundation

/// What is remembered about the reviews folder. The bookmark is the folder; the rest is for when it is unavailable.
nonisolated struct SavedReviewsFolder: Codable, Equatable {
    var bookmark: Data
    var name: String
    var path: String
}

/// The reviews folder, in the app's own UserDefaults.
nonisolated struct ReviewsFolderStore {
    static let key = "ReviewsFolder"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> SavedReviewsFolder? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(SavedReviewsFolder.self, from: $0) }
    }

    /// Nil forgets the folder.
    func save(_ folder: SavedReviewsFolder?) {
        guard let folder else {
            defaults.removeObject(forKey: Self.key)
            return
        }
        guard let data = try? JSONEncoder().encode(folder) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
