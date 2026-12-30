import Foundation

/// One row in a document list.
public struct DocumentListing: Hashable, Sendable, Codable {
    public let id: DocumentID
    public let displayName: String
    public let contentHash: ContentHash
    /// When the server says the document was last modified.
    public let modifiedAt: Date
    /// The group the document belongs to, and where it is inside a watched folder.
    public let origin: DocumentOrigin

    public init(
        id: DocumentID,
        displayName: String,
        contentHash: ContentHash,
        modifiedAt: Date,
        origin: DocumentOrigin = .dropped
    ) {
        self.id = id
        self.displayName = displayName
        self.contentHash = contentHash
        self.modifiedAt = modifiedAt
        self.origin = origin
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
    /// ``reviewNotSaved``, because nobody has chosen a reviews folder on the Mac, or it is not there now.
    case noReviewsFolder

    /// The reason every version 3 peer knows. One that is more exact travels beside it as a detail.
    fileprivate var baseline: FerryMessageError {
        self == .noReviewsFolder ? .reviewNotSaved : self
    }
}

/// One ferry message. The codec turns this into the frame payload.
public enum FerryMessage: Hashable, Sendable {
    /// `deviceName` is the viewer's name. Empty means the sender has no name to show.
    case hello(protocolVersion: UInt16, deviceName: String)
    case listDocuments
    case documentList([DocumentListing])
    case fetchDocument(id: DocumentID)
    case document(DocumentBody)
    /// The document's text, date, or folder name changed. The row is the whole new listing, not the text.
    case documentChanged(DocumentListing)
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
        case detail
        case deviceName
        case listing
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
        case .documentChanged(let listing):
            try container.encode(Kind.documentChanged, forKey: .kind)
            try container.encode(listing, forKey: .listing)
        case .documentRemoved(let id):
            try container.encode(Kind.documentRemoved, forKey: .kind)
            try container.encode(id, forKey: .id)
        case .documentAdded(let listing):
            try container.encode(Kind.documentAdded, forKey: .kind)
            try container.encode(listing, forKey: .listing)
        case .review(let review):
            try container.encode(Kind.review, forKey: .kind)
            try container.encode(review, forKey: .review)
        case .reviewReceived(let id):
            try container.encode(Kind.reviewReceived, forKey: .kind)
            try container.encode(id, forKey: .id)
        case .error(let reason):
            try container.encode(Kind.error, forKey: .kind)
            try container.encode(reason.baseline, forKey: .reason)
            if reason != reason.baseline {
                try container.encode(reason, forKey: .detail)
            }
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
            self = .documentChanged(try container.decode(DocumentListing.self, forKey: .listing))
        case .documentRemoved:
            self = .documentRemoved(id: try container.decode(DocumentID.self, forKey: .id))
        case .documentAdded:
            self = .documentAdded(try container.decode(DocumentListing.self, forKey: .listing))
        case .review:
            self = .review(try container.decode(Review.self, forKey: .review))
        case .reviewReceived:
            self = .reviewReceived(id: try container.decode(ReviewID.self, forKey: .id))
        case .error:
            let reason = try container.decode(FerryMessageError.self, forKey: .reason)
            // A detail this build does not know is ignored. The reason still stands without it.
            let detail = (try? container.decodeIfPresent(String.self, forKey: .detail)).flatMap(FerryMessageError.init)
            self = .error(detail?.baseline == reason ? detail ?? reason : reason)
        }
    }
}
