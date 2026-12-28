#if os(macOS)
import Foundation

/// Failures while writing a received review.
public enum ReviewFileError: Error, Equatable, Sendable {
    /// The folder or the file could not be written.
    case notWritten
    /// The saved review is no longer where it was written.
    case missing
}

/// The folder the Mac keeps received reviews in. Mac only: the viewer never writes a review.
public struct ReviewFolder: Sendable {
    /// `MarkdownFerry Reviews`, inside Documents.
    public static let folderName = "MarkdownFerry Reviews"

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// The folder in the person's own Documents. A sandboxed app's `documentDirectory` is its container instead.
    public static var documents: ReviewFolder {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return ReviewFolder(
            directory: URL(filePath: home, directoryHint: .isDirectory)
                .appending(path: "Documents", directoryHint: .isDirectory)
                .appending(path: folderName, directoryHint: .isDirectory)
        )
    }

    /// Writes the review and returns its file, creating the folder when it is not there.
    ///
    /// A review with the same id is a retry and replaces the file it wrote before. Any other file is left alone.
    @concurrent
    public func save(_ review: Review) async throws(ReviewFileError) -> URL {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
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
