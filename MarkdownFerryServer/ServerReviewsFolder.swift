import AppKit
import FerryKit
import Foundation
import Observation

/// The folder received reviews are saved in. The person chooses it, and it is remembered as a bookmark.
///
/// Its sandbox access is held while it is the chosen folder. Nothing watches it: it is looked at when a review
/// arrives, when someone looks at the window, and when a disk is connected.
@MainActor
@Observable
final class ServerReviewsFolder {
    enum State: Equatable {
        case notChosen
        case available(name: String, path: String)
        /// Deleted, in the Trash, or on a disk that is not connected. It is still remembered.
        case unavailable(name: String, path: String)
    }

    private(set) var state = State.notChosen

    @ObservationIgnored private let store: ReviewsFolderStore?
    @ObservationIgnored private var saved: SavedReviewsFolder?
    @ObservationIgnored private var bookmark: FolderBookmark?
    @ObservationIgnored private var folder: ReviewFolder?
    @ObservationIgnored private let mounts = MountObserver()

    /// A nil store keeps nothing, for a preview.
    init(store: ReviewsFolderStore?) {
        self.store = store
        mounts.onMount = { [weak self] in self?.check() }
        guard let saved = store?.load() else { return }
        self.saved = saved
        bookmark = FolderBookmark(data: saved.bookmark, access: .readWrite)
        // Shown as it was until the first look says otherwise.
        state = .available(name: saved.name, path: saved.path)
        check()
    }

    /// Where the folder panel starts: the present folder, or the usual one.
    var panelDirectory: URL {
        folder?.directory ?? ReviewFolder.suggestedDirectory
    }

    /// Makes `url` the reviews folder. False when it cannot be written in, which leaves the folder as it was.
    ///
    /// Call this while the URL from the panel is still valid.
    func choose(_ url: URL) async -> Bool {
        guard let chosen = try? FolderBookmark(url: url, access: .readWrite),
              let access = await Self.open(chosen),
              FileManager.default.isWritableFile(atPath: access.url.path) else { return false }
        bookmark = chosen
        show(access, from: chosen)
        return true
    }

    /// The folder as it is now, following a move. Nil when none is chosen or it is not there.
    func locate() async -> ReviewFolder? {
        while let looked = bookmark {
            let access = await Self.open(looked)
            // Another folder was chosen in the meantime. That is the one to look for.
            guard looked === bookmark else { continue }
            if let access {
                show(access, from: looked)
            } else if let saved {
                folder = nil
                state = .unavailable(name: saved.name, path: saved.path)
            }
            return folder
        }
        return nil
    }

    func check() {
        Task { [weak self] in _ = await self?.locate() }
    }

    /// Opens the folder in Finder. False when Finder could not.
    func reveal() -> Bool {
        guard let folder else { return false }
        return NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: folder.directory.path)
    }

    /// Ends the folder's sandbox access. It is still remembered. For quitting.
    func close() {
        bookmark = nil
        folder = nil
    }

    #if DEBUG
    /// Puts the app back to having no reviews folder, after a check from the command line.
    func forget() {
        (saved, bookmark, folder, state) = (nil, nil, nil, .notChosen)
        store?.save(nil)
    }
    #endif

    private func show(_ access: FolderAccess, from bookmark: FolderBookmark) {
        let path = VendedFileRules.identity(of: access.url)
        if let saved, saved.path != path {
            bookmark.renew(for: access.url)
        }
        let current = SavedReviewsFolder(bookmark: bookmark.data, name: access.url.lastPathComponent, path: path)
        if current != saved {
            saved = current
            store?.save(current)
        }
        folder = ReviewFolder(access)
        let shown = State.available(name: current.name, path: path)
        if shown != state {
            state = shown
        }
    }

    /// Off the main actor, because the folder can be on a slow disk.
    @concurrent
    private static func open(_ bookmark: FolderBookmark) async -> FolderAccess? {
        bookmark.open()
    }
}
