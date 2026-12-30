import Foundation
import Observation
import FerryKit

/// The documents this Mac is vending right now.
///
/// The list is the registry's summaries. File bytes stay on disk and are read again on each
/// request. Bookmarks live only in the file sources, and only until this object is released.
@MainActor
@Observable
final class ServerDocuments {
    private(set) var documents: [VendedDocument] = []
    private(set) var status: String?

    @ObservationIgnored private let registry: VendedDocumentRegistry
    @ObservationIgnored private var paths: [String: DocumentID] = [:]

    init(registry: VendedDocumentRegistry) {
        self.registry = registry
    }

    /// Imports files the user picked. Call this while those URLs are still valid.
    func add(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if urls.count == 1, let url = urls.first {
            let prepared = Self.prepare(url)
            status = Self.status(for: commit(prepared), name: prepared.name)
            return
        }

        var added = 0
        var skipped = 0
        for url in urls {
            switch commit(Self.prepare(url)) {
            case .added:
                added += 1
            case .duplicate, .rejected, .unreadable:
                skipped += 1
            }
        }
        if skipped == 0 {
            status = "Vending \(added) files."
        } else if added == 0 {
            status = "None of those files could be vended."
        } else {
            status = "Vending \(added) files. \(skipped) were skipped."
        }
    }

    func remove(_ id: DocumentID) {
        guard let name = documents.first(where: { $0.id == id })?.displayName else { return }
        guard registry.remove(id) else { return }
        paths = paths.filter { $0.value != id }
        documents.removeAll { $0.id == id }
        status = "Stopped vending \(name)."
    }

    /// Stops vending everything and ends each file's sandbox access. For quitting.
    func close() {
        for document in documents {
            registry.remove(document.id)
        }
        documents = []
        paths = [:]
    }

    func importerFailed() {
        status = "The file could not be opened."
    }

    /// Vends one dropped file, or says why not.
    func accept(_ prepared: PreparedDocument) {
        status = Self.status(for: commit(prepared), name: prepared.name)
    }

    private func commit(_ prepared: PreparedDocument) -> AddOutcome {
        switch prepared {
        case .rejected:
            return .rejected
        case .unreadable:
            return .unreadable
        case .ready(let file):
            if paths[file.path] != nil {
                return .duplicate
            }
            do {
                let id = try registry.add(
                    displayName: file.displayName,
                    locationHint: file.locationHint,
                    source: file.source
                )
                paths[file.path] = id
                documents.append(
                    VendedDocument(id: id, displayName: file.displayName, locationHint: file.locationHint)
                )
                return .added
            } catch {
                return .unreadable
            }
        }
    }

    /// Returns a bookmark, not the file's text. A drop calls this on the provider's queue, before the URL expires.
    nonisolated static func prepare(_ url: URL) -> PreparedDocument {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        guard VendedFileRules.accepts(url) else { return .rejected }
        do {
            let source = try SecurityScopedFileSource(url: url)
            return .ready(
                PreparedFile(
                    path: VendedFileRules.identity(of: url),
                    displayName: VendedFileRules.displayName(for: url),
                    locationHint: VendedFileRules.locationHint(for: url),
                    source: source
                )
            )
        } catch {
            return .unreadable
        }
    }

    private static func status(for outcome: AddOutcome, name: String?) -> String {
        switch outcome {
        case .added:
            if let name {
                return "Vending \(name)."
            }
            return "Vending the file."
        case .duplicate:
            if let name {
                return "Already vending \(name)."
            }
            return "Already vending that file."
        case .rejected:
            return "Only markdown and plain text can be vended."
        case .unreadable:
            return "The file could not be read."
        }
    }
}

private enum AddOutcome {
    case added
    case duplicate
    case rejected
    case unreadable
}

nonisolated struct PreparedFile: Sendable {
    let path: String
    let displayName: String
    let locationHint: String
    let source: SecurityScopedFileSource
}

/// A file that was checked and bookmarked, or the reason it cannot be vended.
nonisolated enum PreparedDocument: Sendable {
    case ready(PreparedFile)
    case rejected
    case unreadable

    var name: String? {
        if case .ready(let file) = self {
            return file.displayName
        }
        return nil
    }
}
