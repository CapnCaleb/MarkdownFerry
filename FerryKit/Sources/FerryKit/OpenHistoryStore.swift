import Foundation

/// Why the history file could not be read or written.
public enum OpenHistoryError: Error, Equatable, Sendable, CustomStringConvertible {
    case unreadable
    case unwritable

    public var description: String {
        switch self {
        case .unreadable:
            "The history could not be read."
        case .unwritable:
            "The history could not be saved."
        }
    }
}

/// Reads and writes the history file.
///
/// The file is a JSON array of file names, computer names, and open dates.
/// It does not hold document text, paths, or bookmarks. The viewer keeps it in
/// Application Support. Tests pass a temporary file. A missing file is empty
/// history and is not created by reading.
public struct OpenHistoryStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `MarkdownFerry/history.json` in Application Support, not in Documents.
    public static var applicationSupportURL: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "MarkdownFerry", directoryHint: .isDirectory)
            .appending(path: "history.json", directoryHint: .notDirectory)
    }

    public func load() throws(OpenHistoryError) -> OpenHistory {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            if Self.isMissing(error) {
                return OpenHistory()
            }
            throw .unreadable
        }
        do {
            let entries = try JSONDecoder().decode([OpenHistoryEntry].self, from: data)
            return OpenHistory(entries: entries)
        } catch {
            throw .unreadable
        }
    }

    public func save(_ history: OpenHistory) throws(OpenHistoryError) {
        let data: Data
        do {
            data = try JSONEncoder().encode(history.entries)
        } catch {
            throw .unwritable
        }
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw .unwritable
        }
    }

    private static func isMissing(_ error: any Error) -> Bool {
        if let cocoa = error as? CocoaError, cocoa.code == .fileReadNoSuchFile {
            return true
        }
        let nsError = error as NSError
        return nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileReadNoSuchFileError
    }
}
