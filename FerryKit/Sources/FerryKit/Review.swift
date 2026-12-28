import Foundation

/// Stable identity of one review. A retry sends the same id, so the Mac can tell it from a new review.
public struct ReviewID: Hashable, Sendable, Codable, CustomStringConvertible {
    /// Characters of the id that go in a file name.
    static let shortCharacterCount = 8

    public let rawValue: UUID

    public init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue.uuidString.lowercased() }

    /// The start of the id, short enough to read in a file name.
    public var short: String { String(description.prefix(Self.shortCharacterCount)) }
}

/// Text taken from a document, as the reader showed it.
public enum ReviewQuote: Hashable, Sendable {
    case prose(String)
    /// `language` is the fence tag, when the block had one.
    case code(String, language: String?)

    public var text: String {
        switch self {
        case .prose(let text), .code(let text, _):
            text
        }
    }

    /// Blank quotes are not worth keeping. Prose loses the space around it. Code keeps its indentation.
    public var trimmed: ReviewQuote? {
        switch self {
        case .prose(let text):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : .prose(trimmed)
        case .code(let text, let language):
            guard text.contains(where: { !$0.isWhitespace }) else { return nil }
            return .code(text.trimmingCharacters(in: .newlines), language: language)
        }
    }
}

extension ReviewQuote: Codable {
    private enum Kind: String, Codable {
        case prose
        case code
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case text
        case language
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .text)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .prose:
            self = .prose(text)
        case .code:
            self = .code(text, language: try container.decodeIfPresent(String.self, forKey: .language))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        switch self {
        case .prose:
            try container.encode(Kind.prose, forKey: .kind)
        case .code(_, let language):
            try container.encode(Kind.code, forKey: .kind)
            try container.encodeIfPresent(language, forKey: .language)
        }
    }
}

/// One entry in a review: a clip with an optional note, or a note on its own.
public struct ReviewItem: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    /// Empty for a note on its own. A selection that crosses a code block is prose, then code, then prose.
    public let quotes: [ReviewQuote]
    public var note: String
    /// The version of the document the quote came from. Nil for a note on its own.
    public let contentHash: ContentHash?

    public init(id: UUID = UUID(), quotes: [ReviewQuote] = [], note: String = "", contentHash: ContentHash? = nil) {
        self.id = id
        self.quotes = quotes
        self.note = note
        self.contentHash = contentHash
    }

    /// A note on its own with nothing written in it.
    public var isBlank: Bool {
        quotes.isEmpty && note.allSatisfy(\.isWhitespace)
    }
}

/// A finished review of one document, ready to send or share.
public struct Review: Identifiable, Hashable, Sendable, Codable {
    public let id: ReviewID
    public let documentName: String
    /// The Mac the document came from. Nil for a file opened on the device.
    public let macName: String?
    /// The version the reader had open when the review was finished.
    public let contentHash: ContentHash
    public let createdAt: Date
    public let items: [ReviewItem]

    public init(
        id: ReviewID,
        documentName: String,
        macName: String?,
        contentHash: ContentHash,
        createdAt: Date,
        items: [ReviewItem]
    ) {
        self.id = id
        self.documentName = documentName
        self.macName = macName
        self.contentHash = contentHash
        self.createdAt = createdAt
        self.items = items
    }
}
