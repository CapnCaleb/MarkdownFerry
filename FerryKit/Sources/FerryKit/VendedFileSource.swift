import Foundation

/// Bytes of one file at the moment it was read.
public struct VendedFileContents: Equatable, Sendable {
    public let markdown: String
    public let modifiedAt: Date

    public init(markdown: String, modifiedAt: Date) {
        self.markdown = markdown
        self.modifiedAt = modifiedAt
    }
}

/// Why a vended file could not be read.
public enum VendedFileError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The file is gone, or the bookmark could not be used.
    case unreadable
    /// The file is not UTF-8 text.
    case notUTF8
    /// No vended document has that id.
    case notVended

    public var description: String {
        switch self {
        case .unreadable:
            "The file could not be read."
        case .notUTF8:
            "The file is not UTF-8 text."
        case .notVended:
            "That document is not being vended."
        }
    }
}

/// Stops one file watch. Cancelling more than once does nothing.
public protocol VendedFileWatch: Sendable {
    func cancel()
}

/// Reads a vended file from disk, each time it is asked.
public protocol VendedFileReader: Sendable {
    func read() throws(VendedFileError) -> VendedFileContents
}

/// Reads a vended file and reports when it may have changed.
///
/// The registry reads through this on every list and fetch. A watch fires when the
/// file might be different; it does not carry the new bytes. Tests pass their own source.
public protocol VendedFileSource: VendedFileReader {
    /// `handler` may run on any thread, and may run again before the previous call returns.
    func watch(_ handler: @escaping @Sendable () -> Void) -> any VendedFileWatch
}
