import FerryKit
import Foundation

/// What is remembered about one watched folder. The bookmark is the folder; the rest is for when it is unavailable.
nonisolated struct SavedFolder: Codable, Equatable {
    /// Minted once, so the phone's section is the same one after a relaunch.
    let id: WatchedFolderID
    var bookmark: Data
    var name: String
    var path: String
}

/// The watched folders, in the app's own UserDefaults. No file names and no text are saved.
nonisolated struct WatchedFolderStore {
    static let key = "WatchedFolders"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> [SavedFolder] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([SavedFolder].self, from: data)) ?? []
    }

    func save(_ folders: [SavedFolder]) {
        guard let data = try? JSONEncoder().encode(folders) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
