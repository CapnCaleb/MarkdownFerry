import CoreTransferable
import FerryKit
import Foundation
import UniformTypeIdentifiers

/// A review as a markdown file for the share sheet. The bytes are made when a destination asks for them,
/// and this app does not write them anywhere.
nonisolated struct SharedReview: Transferable {
    let review: Review

    var fileName: String { ReviewFileName.name(for: review) }
    var data: Data { Data(ReviewMarkdown.text(for: review).utf8) }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .markdown) { $0.data }
            .suggestedFileName { $0.fileName }
    }
}
