import Foundation

/// One row in a document list.
public struct DocumentListing: Hashable, Sendable, Codable {
    public let id: DocumentID
    public let displayName: String
    public let contentHash: ContentHash
    /// When the server says the document was last modified.
    public let modifiedAt: Date

    public init(id: DocumentID, displayName: String, contentHash: ContentHash, modifiedAt: Date) {
        self.id = id
        self.displayName = displayName
        self.contentHash = contentHash
        self.modifiedAt = modifiedAt
    }
}

/// One fetched document. The markdown is Unicode text, carried as UTF-8 on the wire.
public struct DocumentBody: Hashable, Sendable {
    public let id: DocumentID
    public let displayName: String
    public let contentHash: ContentHash
    public let markdown: String

    public init(id: DocumentID, displayName: String, markdown: String) {
        self.id = id
        self.displayName = displayName
        self.markdown = markdown
        self.contentHash = ContentHash(of: markdown)
    }
}

/// Why a peer rejected a request. The set stays small on purpose.
public enum FerryMessageError: String, Codable, Sendable, Hashable {
    case notFound
    case unsupportedVersion
    case malformedMessage
    case frameTooLarge
    /// The Mac understood the review and could not write it.
    case reviewNotSaved
}

/// One ferry message. The codec turns this into the frame payload.
public enum FerryMessage: Hashable, Sendable {
    /// `deviceName` is the viewer's name. Empty means the sender has no name to show.
    case hello(protocolVersion: UInt16, deviceName: String)
    case listDocuments
    case documentList([DocumentListing])
    case fetchDocument(id: DocumentID)
    case document(DocumentBody)
    case documentChanged(id: DocumentID, contentHash: ContentHash)
    case documentRemoved(id: DocumentID)
    /// A document the Mac started vending after the list was sent. The row is the whole listing.
    case documentAdded(DocumentListing)
    /// A finished review, from the viewer to the Mac its document came from.
    case review(Review)
    /// The Mac saved the review with this id. Sending the same id again replaces it.
    case reviewReceived(id: ReviewID)
    case error(FerryMessageError)

    /// Hello for ``FerryProtocol/version``. `deviceName` is fitted with ``FerryDeviceName/fitting(_:)``.
    public static func hello(deviceName: String = "") -> FerryMessage {
        .hello(protocolVersion: FerryProtocol.version, deviceName: FerryDeviceName.fitting(deviceName))
    }
}

extension FerryMessage: Codable {
    private enum Kind: String, Codable {
        case hello
        case listDocuments
        case documentList
        case fetchDocument
        case document
        case documentChanged
        case documentRemoved
        case documentAdded
        case review
        case reviewReceived
        case error
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case protocolVersion
        case documents
        case id
        case displayName
        case contentHash
        case markdown
        case reason
        case deviceName
        case modifiedAt
        case review
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .hello(let protocolVersion, let deviceName):
            try container.encode(Kind.hello, forKey: .kind)
            try container.encode(protocolVersion, forKey: .protocolVersion)
            try container.encode(deviceName, forKey: .deviceName)
        case .listDocuments:
            try container.encode(Kind.listDocuments, forKey: .kind)
        case .documentList(let documents):
            try container.encode(Kind.documentList, forKey: .kind)
            try container.encode(documents, forKey: .documents)
        case .fetchDocument(let id):
            try container.encode(Kind.fetchDocument, forKey: .kind)
            try container.encode(id, forKey: .id)
        case .document(let body):
            try container.encode(Kind.document, forKey: .kind)
            try container.encode(body.id, forKey: .id)
            try container.encode(body.displayName, forKey: .displayName)
            try container.encode(body.contentHash, forKey: .contentHash)
            try container.encode(body.markdown, forKey: .markdown)
        case .documentChanged(let id, let contentHash):
            try container.encode(Kind.documentChanged, forKey: .kind)
            try container.encode(id, forKey: .id)
            try container.encode(contentHash, forKey: .contentHash)
        case .documentRemoved(let id):
            try container.encode(Kind.documentRemoved, forKey: .kind)
            try container.encode(id, forKey: .id)
        case .documentAdded(let listing):
            try container.encode(Kind.documentAdded, forKey: .kind)
            try container.encode(listing.id, forKey: .id)
            try container.encode(listing.displayName, forKey: .displayName)
            try container.encode(listing.contentHash, forKey: .contentHash)
            try container.encode(listing.modifiedAt, forKey: .modifiedAt)
        case .review(let review):
            try container.encode(Kind.review, forKey: .kind)
            try container.encode(review, forKey: .review)
        case .reviewReceived(let id):
            try container.encode(Kind.reviewReceived, forKey: .kind)
            try container.encode(id, forKey: .id)
        case .error(let reason):
            try container.encode(Kind.error, forKey: .kind)
            try container.encode(reason, forKey: .reason)
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .hello:
            let protocolVersion = try container.decode(UInt16.self, forKey: .protocolVersion)
            let deviceName = try container.decode(String.self, forKey: .deviceName)
            self = .hello(protocolVersion: protocolVersion, deviceName: deviceName)
        case .listDocuments:
            self = .listDocuments
        case .documentList:
            self = .documentList(try container.decode([DocumentListing].self, forKey: .documents))
        case .fetchDocument:
            self = .fetchDocument(id: try container.decode(DocumentID.self, forKey: .id))
        case .document:
            let id = try container.decode(DocumentID.self, forKey: .id)
            let displayName = try container.decode(String.self, forKey: .displayName)
            let contentHash = try container.decode(ContentHash.self, forKey: .contentHash)
            let markdown = try container.decode(String.self, forKey: .markdown)
            guard ContentHash(of: markdown) == contentHash else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: decoder.codingPath, debugDescription: "Content hash does not match the markdown.")
                )
            }
            self = .document(DocumentBody(id: id, displayName: displayName, markdown: markdown))
        case .documentChanged:
            self = .documentChanged(
                id: try container.decode(DocumentID.self, forKey: .id),
                contentHash: try container.decode(ContentHash.self, forKey: .contentHash)
            )
        case .documentRemoved:
            self = .documentRemoved(id: try container.decode(DocumentID.self, forKey: .id))
        case .documentAdded:
            self = .documentAdded(
                DocumentListing(
                    id: try container.decode(DocumentID.self, forKey: .id),
                    displayName: try container.decode(String.self, forKey: .displayName),
                    contentHash: try container.decode(ContentHash.self, forKey: .contentHash),
                    modifiedAt: try container.decode(Date.self, forKey: .modifiedAt)
                )
            )
        case .review:
            self = .review(try container.decode(Review.self, forKey: .review))
        case .reviewReceived:
            self = .reviewReceived(id: try container.decode(ReviewID.self, forKey: .id))
        case .error:
            self = .error(try container.decode(FerryMessageError.self, forKey: .reason))
        }
    }
}
