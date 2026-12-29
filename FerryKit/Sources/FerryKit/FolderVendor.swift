#if os(macOS)

import Foundation

/// Keeps the registry in step with one watched folder.
///
/// A file keeps its id for as long as it stays at its path, however it is saved. A rename is a removal and
/// an addition.
@MainActor
public final class FolderVendor {
    public let id: WatchedFolderID
    private let registry: VendedDocumentRegistry
    private var name = ""
    private var vended: [String: (id: DocumentID, file: FolderFile)] = [:]

    public init(id: WatchedFolderID, registry: VendedDocumentRegistry) {
        self.id = id
        self.registry = registry
    }

    /// Adds, updates, and removes documents until they match `state`.
    ///
    /// `watcher` is the one that reported it. Its files are read through it.
    public func apply(_ state: FolderState, from watcher: FolderWatcher) {
        guard case .available(let snapshot) = state else {
            removeAll()
            return
        }
        for (path, document) in vended where snapshot.files[path] == nil {
            registry.remove(document.id)
            vended[path] = nil
        }
        let newName = WatchedFolderName.displayName(for: snapshot.root)
        let isRenamed = newName != name
        name = newName
        for (path, file) in snapshot.files.sorted(by: { $0.key < $1.key }) {
            let origin = DocumentOrigin.folder(id: id, name: newName, path: path)
            guard let known = vended[path] else {
                let documentID = registry.add(
                    displayName: (path as NSString).lastPathComponent,
                    locationHint: newName,
                    origin: origin,
                    contentHash: file.contentHash,
                    modifiedAt: file.modifiedAt,
                    reader: FolderFileReader(root: watcher.root, path: path)
                )
                vended[path] = (documentID, file)
                continue
            }
            guard isRenamed || known.file != file else { continue }
            registry.update(known.id, origin: origin, contentHash: file.contentHash, modifiedAt: file.modifiedAt)
            vended[path] = (known.id, file)
        }
    }

    /// Stops vending everything in the folder.
    public func removeAll() {
        for document in vended.values {
            registry.remove(document.id)
        }
        vended.removeAll()
    }
}

#endif
