import Foundation
import UniformTypeIdentifiers

/// One item of a drop: a file to vend, or a folder to watch. It is bookmarked before its URL expires.
nonisolated enum DroppedItem: Sendable {
    case file(PreparedDocument)
    case folder(PreparedFolder)

    init(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        self = VendedFileRules.isFolder(url)
            ? .folder(ServerFolders.prepare(url))
            : .file(ServerDocuments.prepare(url))
    }
}

extension ServerSession {
    /// Accepts a drop on the window. Each item goes where it belongs, so files and folders can be mixed.
    func receive(_ providers: [NSItemProvider]) -> Bool {
        let items = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !items.isEmpty else { return false }
        for provider in items {
            // Asking for the file representation of a file URL answers with a temporary file that has the URL
            // written in it. The object is the URL of the item itself, with its sandbox access.
            _ = provider.loadObject(ofClass: URL.self) { [weak self] url, _ in
                guard let url else { return }
                let item = DroppedItem(url)
                Task { @MainActor [weak self] in
                    self?.accept(item)
                }
            }
        }
        return true
    }

    private func accept(_ item: DroppedItem) {
        switch item {
        case .file(let document):
            documents.accept(document)
        case .folder(let folder):
            folders.watch(folder)
        }
    }
}
