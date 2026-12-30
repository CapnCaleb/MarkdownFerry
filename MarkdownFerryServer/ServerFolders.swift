import AppKit
import FerryKit
import Foundation
import Observation

/// One watched folder, as the window shows it.
struct WatchedFolder: Identifiable, Equatable {
    enum Phase: Equatable {
        case scanning
        case watching(count: Int, skipped: [String])
        case unavailable
    }

    let id: WatchedFolderID
    var name: String
    var path: String
    var phase: Phase

    /// How many documents there are, and any that could not be vended.
    var summary: String {
        switch phase {
        case .scanning:
            return "Looking for markdown…"
        case .unavailable:
            return "Unavailable. Folder or disk not found."
        case .watching(let count, let skipped):
            let documents = count == 1 ? "1 document" : "\(count) documents"
            guard !skipped.isEmpty else { return documents }
            return "\(documents). Skipped, not UTF-8 text: \(skipped.joined(separator: ", "))"
        }
    }
}

/// The folders this Mac is watching. Their markdown is vended with the dropped files.
///
/// Folders are remembered across launches as bookmarks that allow reading only. Each has a watcher, which
/// ends when it is stopped or this object is released.
@MainActor
@Observable
final class ServerFolders {
    private(set) var folders: [WatchedFolder] = []
    private(set) var status: String?

    @ObservationIgnored private let registry: VendedDocumentRegistry
    /// Nil keeps nothing, for a preview.
    @ObservationIgnored private let store: WatchedFolderStore?
    @ObservationIgnored private var saved: [SavedFolder]
    @ObservationIgnored private var watches: [WatchedFolderID: Watch] = [:]
    @ObservationIgnored private let mounts = MountObserver()

    init(registry: VendedDocumentRegistry, store: WatchedFolderStore?) {
        self.registry = registry
        self.store = store
        saved = store?.load() ?? []
        mounts.onMount = { [weak self] in self?.checkLocations() }
        registry.onLook = { [weak self] in self?.checkLocations() }
        for folder in saved {
            folders.append(WatchedFolder(id: folder.id, name: folder.name, path: folder.path, phase: .scanning))
            start(folder.id, bookmark: FolderBookmark(data: folder.bookmark), path: folder.path)
        }
    }

    /// Watches the folders picked in the panel. Call this while those URLs are still valid.
    func watch(_ urls: [URL]) {
        for url in urls {
            watch(Self.prepare(url))
        }
    }

    /// Watches one folder, or says why not. A folder that is already watched is left alone.
    func watch(_ prepared: PreparedFolder) {
        guard let bookmark = prepared.bookmark else {
            status = "\(prepared.name) could not be read."
            return
        }
        if let index = folders.firstIndex(where: { $0.path == prepared.path }) {
            guard folders[index].phase == .unavailable else {
                status = "Already watching \(prepared.name)."
                return
            }
            // Its old bookmark leads nowhere. Choosing the folder again is what brings it back.
            folders[index].phase = .scanning
            start(folders[index].id, bookmark: bookmark, path: prepared.path)
        } else {
            let id = WatchedFolderID()
            saved.append(SavedFolder(id: id, bookmark: bookmark.data, name: prepared.name, path: prepared.path))
            folders.append(WatchedFolder(id: id, name: prepared.name, path: prepared.path, phase: .scanning))
            start(id, bookmark: bookmark, path: prepared.path)
            store?.save(saved)
        }
        status = "Watching \(prepared.name)."
    }

    /// Stops watching. Its documents leave every phone, and nothing in the folder is touched.
    func stop(_ id: WatchedFolderID) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        let folder = folders.remove(at: index)
        let watch = watches.removeValue(forKey: id)
        watch?.watcher.cancel()
        watch?.vendor.removeAll()
        saved.removeAll { $0.id == id }
        store?.save(saved)
        status = "Stopped watching \(folder.name)."
    }

    /// Ends every watch and its sandbox access. The folders are still remembered. For quitting.
    func close() {
        for watch in watches.values {
            watch.watcher.cancel()
            watch.vendor.removeAll()
        }
        watches = [:]
    }

    func importerFailed() {
        status = "The folder could not be opened."
    }

    /// Opens the folder in Finder. Finder does not show a hidden folder in its parent, so its contents are shown.
    func reveal(_ id: WatchedFolderID) {
        guard let folder = folders.first(where: { $0.id == id }) else { return }
        if !NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: folder.path) {
            status = "\(folder.name) could not be shown in Finder."
        }
    }

    /// Finds any folder that is not where it was: its project was renamed, or its disk was just connected.
    ///
    /// The sandbox sends no event for either, so this runs when the window opens, a phone asks, or a disk mounts.
    func checkLocations() {
        for watch in watches.values {
            watch.watcher.check()
        }
    }

    /// Returns a bookmark. A drop calls this on the provider's queue, before the URL expires.
    nonisolated static func prepare(_ url: URL) -> PreparedFolder {
        PreparedFolder(
            name: WatchedFolderName.displayName(for: url),
            path: VendedFileRules.identity(of: url),
            bookmark: try? FolderBookmark(url: url)
        )
    }

    private func start(_ id: WatchedFolderID, bookmark: FolderBookmark, path: String) {
        let watcher = FolderWatcher(bookmark: bookmark, lastKnownPath: path)
        let previous = watches[id]
        previous?.watcher.cancel()
        let vendor = previous?.vendor ?? FolderVendor(id: id, registry: registry)
        watches[id] = Watch(bookmark: bookmark, watcher: watcher, vendor: vendor)
        let states = watcher.states
        // The watcher's release ends `states`, which ends this task. It does not keep this object alive.
        Task { [weak self, weak watcher] in
            for await state in states {
                guard let watcher else { return }
                self?.apply(state, to: id, from: watcher)
            }
        }
    }

    private func apply(_ state: FolderState, to id: WatchedFolderID, from watcher: FolderWatcher) {
        // A state can arrive after its folder was stopped, or after its watcher was replaced.
        guard let watch = watches[id], watch.watcher === watcher,
              let index = folders.firstIndex(where: { $0.id == id }) else { return }
        watch.vendor.apply(state, from: watcher)
        var folder = folders[index]
        switch state {
        case .available(let snapshot):
            folder.name = WatchedFolderName.displayName(for: snapshot.root)
            folder.path = VendedFileRules.identity(of: snapshot.root)
            folder.phase = .watching(count: snapshot.files.count, skipped: snapshot.skipped.keys.sorted())
        case .unavailable:
            folder.phase = .unavailable
        }
        if folder != folders[index] {
            folders[index] = folder
        }
        remember(folder, bookmark: watch.bookmark.data)
    }

    /// Saves a renewed bookmark, or a folder that moved.
    private func remember(_ folder: WatchedFolder, bookmark: Data) {
        guard let index = saved.firstIndex(where: { $0.id == folder.id }) else { return }
        let current = SavedFolder(id: folder.id, bookmark: bookmark, name: folder.name, path: folder.path)
        guard current != saved[index] else { return }
        saved[index] = current
        store?.save(saved)
    }
}

/// A folder that was picked or dropped. The bookmark is nil when it could not be read.
nonisolated struct PreparedFolder: Sendable {
    let name: String
    let path: String
    let bookmark: FolderBookmark?
}

/// Says when a disk is connected. The notification center holds it weakly, so releasing it is enough.
final class MountObserver: NSObject {
    var onMount: () -> Void = {}

    override init() {
        super.init()
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(didMount),
            name: NSWorkspace.didMountNotification,
            object: nil
        )
    }

    @objc private func didMount() {
        onMount()
    }
}

private struct Watch {
    let bookmark: FolderBookmark
    let watcher: FolderWatcher
    let vendor: FolderVendor
}
