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
/// ``added`` and ``changed`` carry the listing, with the new hash and date, not the text.
/// The viewer fetches when it wants the bytes.
public enum VendedDocumentEvent: Equatable, Sendable {
    case added(DocumentListing)
    case changed(DocumentListing)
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

    /// Called when a viewer asks for the list, or asks for a document that could not be read.
    ///
    /// Whoever added a watched folder's files uses it to check that the folder is still there.
    @ObservationIgnored public var onLook: (@MainActor () -> Void)?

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
            origin: .dropped,
            reader: source,
            watch: watch,
            lastHash: hash,
            lastModified: contents.modifiedAt
        )
        append(entry)
        return id
    }

    /// Starts vending a file whose folder is watched. The watcher has read it, so it is not read again here.
    ///
    /// The registry does not watch this file or read it for the list. The caller reports edits with
    /// ``update(_:origin:contentHash:modifiedAt:)``.
    @discardableResult
    public func add(
        displayName: String,
        locationHint: String,
        origin: DocumentOrigin,
        contentHash: ContentHash,
        modifiedAt: Date,
        reader: any VendedFileReader
    ) -> DocumentID {
        let entry = Entry(
            id: DocumentID(),
            displayName: displayName,
            locationHint: locationHint,
            origin: origin,
            reader: reader,
            watch: nil,
            lastHash: contentHash,
            lastModified: modifiedAt
        )
        append(entry)
        return entry.id
    }

    /// Records what a folder watcher found for `id`. ``events`` hears about it when anything is different.
    public func update(_ id: DocumentID, origin: DocumentOrigin, contentHash: ContentHash, modifiedAt: Date) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        let before = entry.lastListing
        entry.origin = origin
        entry.lastHash = contentHash
        entry.lastModified = modifiedAt
        guard entry.lastListing != before else { return }
        eventsContinuation.yield(.changed(entry.lastListing))
    }

    private func append(_ entry: Entry) {
        entries.append(entry)
        documents.append(entry.summary)
        eventsContinuation.yield(.added(entry.lastListing))
    }

    /// Stops vending `id` and tells ``events`` that it is gone.
    @discardableResult
    public func remove(_ id: DocumentID) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        let entry = entries.remove(at: index)
        entry.watch?.cancel()
        documents.removeAll { $0.id == id }
        eventsContinuation.yield(.removed(id: id))
        return true
    }

    /// One row per vended document. A dropped file is hashed from a fresh read.
    ///
    /// A watched folder's file is not read: its watcher already reported the latest hash, and a
    /// folder can hold far more files than anyone drops by hand.
    /// A read that fails keeps the last hash so a file mid-save does not vanish from the list.
    /// The text is not kept.
    public func listings() -> [DocumentListing] {
        onLook?()
        return entries.map { entry in
            if entry.watch != nil, let contents = try? entry.reader.read() {
                entry.lastHash = ContentHash(of: contents.markdown)
                entry.lastModified = contents.modifiedAt
            }
            return entry.lastListing
        }
    }

    /// The current text of `id`, read just now.
    public func body(for id: DocumentID) throws(VendedFileError) -> DocumentBody {
        guard let entry = entries.first(where: { $0.id == id }) else {
            throw .notVended
        }
        let contents: VendedFileContents
        do {
            contents = try entry.reader.read()
        } catch {
            onLook?()
            throw error
        }
        // A folder's watcher compares against the last listing it reported, so a fetch leaves that alone.
        if entry.watch != nil {
            entry.lastHash = ContentHash(of: contents.markdown)
            entry.lastModified = contents.modifiedAt
        }
        return DocumentBody(id: id, displayName: entry.displayName, markdown: contents.markdown)
    }

    private func noteChange(_ id: DocumentID) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        guard let contents = try? entry.reader.read() else { return }
        let hash = ContentHash(of: contents.markdown)
        entry.lastModified = contents.modifiedAt
        guard hash != entry.lastHash else { return }
        entry.lastHash = hash
        eventsContinuation.yield(.changed(entry.lastListing))
    }
}

@MainActor
private final class Entry {
    let id: DocumentID
    let displayName: String
    let locationHint: String
    var origin: DocumentOrigin
    let reader: any VendedFileReader
    /// Nil when a folder watcher reports this file.
    let watch: (any VendedFileWatch)?
    var lastHash: ContentHash
    var lastModified: Date

    init(
        id: DocumentID,
        displayName: String,
        locationHint: String,
        origin: DocumentOrigin,
        reader: any VendedFileReader,
        watch: (any VendedFileWatch)?,
        lastHash: ContentHash,
        lastModified: Date
    ) {
        self.id = id
        self.displayName = displayName
        self.locationHint = locationHint
        self.origin = origin
        self.reader = reader
        self.watch = watch
        self.lastHash = lastHash
        self.lastModified = lastModified
    }

    var summary: VendedDocument {
        VendedDocument(id: id, displayName: displayName, locationHint: locationHint)
    }

    var lastListing: DocumentListing {
        DocumentListing(
            id: id,
            displayName: displayName,
            contentHash: lastHash,
            modifiedAt: lastModified,
            origin: origin
        )
    }
}
