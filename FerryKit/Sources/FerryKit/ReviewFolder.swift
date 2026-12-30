#if os(macOS)
import Foundation

/// Failures while writing a received review.
public enum ReviewFileError: Error, Equatable, Sendable {
    /// The folder or the file could not be written.
    case notWritten
    /// The reviews folder is not there. It is not made again, because the person chose where it is.
    case noFolder
    /// The saved review is no longer where it was written.
    case missing
}

/// The folder the Mac keeps received reviews in. Mac only: the viewer never writes a review.
public struct ReviewFolder: Sendable {
    public let directory: URL
    /// Keeps the folder open in the sandbox for as long as this value, or a copy of it, exists.
    private let access: FolderAccess?

    /// A folder this process can already write in.
    public init(directory: URL) {
        self.directory = directory
        access = nil
    }

    /// A folder opened from its bookmark.
    public init(_ access: FolderAccess) {
        directory = access.url
        self.access = access
    }

    /// `~/Documents/MarkdownFerry Reviews`, where the folder panel starts. The sandbox does not say whether it exists.
    ///
    /// A sandboxed app's `documentDirectory` is in its container, so this starts from the person's own home.
    public static var suggestedDirectory: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(filePath: home, directoryHint: .isDirectory)
            .appending(path: "Documents/MarkdownFerry Reviews", directoryHint: .isDirectory)
    }

    /// Writes the review and returns its file. The folder has to be there.
    ///
    /// A review with the same id is a retry and replaces the file it wrote before. Any other file is left alone.
    @concurrent
    public func save(_ review: Review) async throws(ReviewFileError) -> URL {
        guard FolderScanner.isReadableFolder(directory) else { throw .noFolder }
        do {
            var url = directory.appending(path: ReviewFileName.name(for: review), directoryHint: .notDirectory)
            if FileManager.default.fileExists(atPath: url.path), !Self.file(url, holds: review.id) {
                url = directory.appending(path: ReviewFileName.longName(for: review), directoryHint: .notDirectory)
            }
            try Data(ReviewMarkdown.text(for: review).utf8).write(to: url, options: .atomic)
            return url
        } catch {
            throw .notWritten
        }
    }

    /// Copies a saved review into `directory` without replacing anything there.
    @concurrent
    public static func copy(_ file: URL, into directory: URL) async throws(ReviewFileError) -> URL {
        guard FileManager.default.fileExists(atPath: file.path) else { throw .missing }
        let stem = file.deletingPathExtension().lastPathComponent
        var target = directory.appending(path: file.lastPathComponent, directoryHint: .notDirectory)
        var number = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = directory.appending(
                path: "\(stem) \(number).\(file.pathExtension)",
                directoryHint: .notDirectory
            )
            number += 1
        }
        do {
            try FileManager.default.copyItem(at: file, to: target)
            return target
        } catch {
            throw .notWritten
        }
    }

    private static func file(_ url: URL, holds id: ReviewID) -> Bool {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return false }
        return text.hasPrefix("---\nreview: \(id)\n")
    }
}
#endif
