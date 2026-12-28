import Foundation

/// The review being written for one open document. It is a value in memory and is never saved.
///
/// Items stay in the order they were added until the reader moves one.
public struct ReviewDraft: Equatable, Sendable {
    public private(set) var id = ReviewID()
    public private(set) var items: [ReviewItem] = []
    /// When the first item was added.
    public private(set) var createdAt: Date?

    public init() {}

    /// Adds a clip at the end. Returns false when the selection had nothing in it.
    @discardableResult
    public mutating func clip(_ quotes: [ReviewQuote], contentHash: ContentHash, now: Date = Date()) -> Bool {
        let kept = quotes.compactMap(\.trimmed)
        guard !kept.isEmpty else { return false }
        append(ReviewItem(quotes: kept, contentHash: contentHash), now: now)
        return true
    }

    /// Adds an empty note at the end and returns its id.
    public mutating func addNote(now: Date = Date()) -> ReviewItem.ID {
        let item = ReviewItem()
        append(item, now: now)
        return item.id
    }

    public func note(for id: ReviewItem.ID) -> String {
        items.first { $0.id == id }?.note ?? ""
    }

    public mutating func setNote(_ note: String, for id: ReviewItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].note = note
    }

    public mutating func remove(_ ids: Set<ReviewItem.ID>) {
        items.removeAll { ids.contains($0.id) }
        startOverIfEmpty()
    }

    /// Moves items the way a list reports it: `destination` is an index in the list before the move.
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moved = source.filter(items.indices.contains).map { items[$0] }
        let ids = Set(moved.map(\.id))
        let before = items.prefix(max(0, min(destination, items.count))).filter { !ids.contains($0.id) }
        let after = items.dropFirst(max(0, min(destination, items.count))).filter { !ids.contains($0.id) }
        items = before + moved + after
    }

    /// Drops notes with nothing written in them.
    public mutating func removeBlankNotes() {
        items.removeAll(where: \.isBlank)
        startOverIfEmpty()
    }

    public mutating func clear() {
        self = ReviewDraft()
    }

    /// The review as it stands, without blank notes. Nil when nothing would be in it.
    public func review(documentName: String, macName: String?, contentHash: ContentHash) -> Review? {
        let kept = items.filter { !$0.isBlank }
        guard !kept.isEmpty, let createdAt else { return nil }
        return Review(
            id: id,
            documentName: documentName,
            macName: macName,
            contentHash: contentHash,
            createdAt: createdAt,
            items: kept
        )
    }

    /// Removes what was delivered. An item added or changed since then stays, as the start of a new review.
    public mutating func finish(_ sent: Review, now: Date = Date()) {
        let left = items.filter { !$0.isBlank && !sent.items.contains($0) }
        clear()
        guard !left.isEmpty else { return }
        items = left
        createdAt = now
    }

    private mutating func append(_ item: ReviewItem, now: Date) {
        if createdAt == nil {
            createdAt = now
        }
        items.append(item)
    }

    /// An emptied review is over. The next item starts one with its own id and date.
    private mutating func startOverIfEmpty() {
        if items.isEmpty {
            clear()
        }
    }
}
