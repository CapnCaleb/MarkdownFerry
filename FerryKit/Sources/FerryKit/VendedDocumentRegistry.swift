import Foundation
import Observation

/// A document the server is currently vending. The text is not kept here.
public struct VendedDocument: Identifiable, Equatable, Sendable {
    public let id: DocumentID
    public let displayName: String
    public let locationHint: String

    public init(id: DocumentID, displayName: String, locationHint: String) {
        self.id = id
        self.displayName = displayName
        self.locationHint = locationHint
    }
}

/// A change a connected viewer needs to hear about.
///
/// ``added`` is the listing, not the text. ``changed`` carries the new hash, not the text.
/// The viewer fetches when it wants the bytes.
public enum VendedDocumentEvent: Equatable, Sendable {
    case added(DocumentListing)
    case changed(id: DocumentID, contentHash: ContentHash)
    case removed(id: DocumentID)
}

/// The documents this Mac is vending, read from their sources on every request.
///
/// There is no maximum count. Identifiers are minted once and stay put when the text changes.
/// Nothing in here is written to disk. Releasing the registry drops the list.
///
/// ``events`` has one consumer. The document server is that consumer.
@MainActor
@Observable
public final class VendedDocumentRegistry {
    public private(set) var documents: [VendedDocument] = []

    public let events: AsyncStream<VendedDocumentEvent>
    nonisolated private let eventsContinuation: AsyncStream<VendedDocumentEvent>.Continuation
    private var entries: [Entry] = []

    public init() {
        let (stream, continuation) = AsyncStream.makeStream(of: VendedDocumentEvent.self)
        events = stream
        eventsContinuation = continuation
    }

    deinit {
        eventsContinuation.finish()
    }

    /// Starts vending `source`. The first read has to succeed; a file we cannot read is not added.
    @discardableResult
    public func add(
        displayName: String,
        locationHint: String,
        source: any VendedFileSource
    ) throws(VendedFileError) -> DocumentID {
        let contents = try source.read()
        let hash = ContentHash(of: contents.markdown)
        let id = DocumentID()
        let watch = source.watch { [weak self] in
            Task { @MainActor [weak self] in
                self?.noteChange(id)
            }
        }
        let entry = Entry(
            id: id,
            displayName: displayName,
            locationHint: locationHint,
            source: source,
            watch: watch,
            lastHash: hash,
            lastModified: contents.modifiedAt
        )
        entries.append(entry)
        documents.append(entry.summary)
        eventsContinuation.yield(.added(entry.lastListing))
        return id
    }

    /// Stops vending `id` and tells ``events`` that it is gone.
    @discardableResult
    public func remove(_ id: DocumentID) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        let entry = entries.remove(at: index)
        entry.watch.cancel()
        documents.removeAll { $0.id == id }
        eventsContinuation.yield(.removed(id: id))
        return true
    }

    /// One row per vended document, hashed from a fresh read.
    ///
    /// A read that fails keeps the last hash so a file mid-save does not vanish from the list.
    /// The text is not kept.
    public func listings() -> [DocumentListing] {
        entries.map { entry in
            if let contents = try? entry.source.read() {
                let hash = ContentHash(of: contents.markdown)
                entry.lastHash = hash
                entry.lastModified = contents.modifiedAt
                return entry.listing(hash: hash, modifiedAt: contents.modifiedAt)
            }
            return entry.lastListing
        }
    }

    /// The current text of `id`, read just now.
    public func body(for id: DocumentID) throws(VendedFileError) -> DocumentBody {
        guard let entry = entries.first(where: { $0.id == id }) else {
            throw .notVended
        }
        let contents = try entry.source.read()
        let hash = ContentHash(of: contents.markdown)
        entry.lastHash = hash
        entry.lastModified = contents.modifiedAt
        return DocumentBody(id: id, displayName: entry.displayName, markdown: contents.markdown)
    }

    private func noteChange(_ id: DocumentID) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        guard let contents = try? entry.source.read() else { return }
        let hash = ContentHash(of: contents.markdown)
        entry.lastModified = contents.modifiedAt
        guard hash != entry.lastHash else { return }
        entry.lastHash = hash
        eventsContinuation.yield(.changed(id: id, contentHash: hash))
    }
}

@MainActor
private final class Entry {
    let id: DocumentID
    let displayName: String
    let locationHint: String
    let source: any VendedFileSource
    let watch: any VendedFileWatch
    var lastHash: ContentHash
    var lastModified: Date

    init(
        id: DocumentID,
        displayName: String,
        locationHint: String,
        source: any VendedFileSource,
        watch: any VendedFileWatch,
        lastHash: ContentHash,
        lastModified: Date
    ) {
        self.id = id
        self.displayName = displayName
        self.locationHint = locationHint
        self.source = source
        self.watch = watch
        self.lastHash = lastHash
        self.lastModified = lastModified
    }

    var summary: VendedDocument {
        VendedDocument(id: id, displayName: displayName, locationHint: locationHint)
    }

    func listing(hash: ContentHash, modifiedAt: Date) -> DocumentListing {
        DocumentListing(id: id, displayName: displayName, contentHash: hash, modifiedAt: modifiedAt)
    }

    var lastListing: DocumentListing {
        listing(hash: lastHash, modifiedAt: lastModified)
    }
}
