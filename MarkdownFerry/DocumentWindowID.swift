import Foundation

/// Identifies one document window. It is not the document and it does not hold the text.
///
/// The system may restore this value after a relaunch. The text is not restored with it.
nonisolated struct DocumentWindowID: Hashable, Codable, Sendable {
    let rawValue: UUID

    init() {
        rawValue = UUID()
    }

    init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}
