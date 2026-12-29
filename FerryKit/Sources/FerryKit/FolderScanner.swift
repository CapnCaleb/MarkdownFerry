#if os(macOS)

import Darwin
import Foundation
import Synchronization

/// How a watched folder is named on the Mac and on the phone.
public enum WatchedFolderName {
    /// The folder a project keeps its plans in. Every project's is called the same, so the project names it.
    public static let projectFolder = ".ferry"

    /// The folder's own name, or its parent's name when the folder is a project's `.ferry`.
    public static func displayName(for folder: URL) -> String {
        let name = folder.lastPathComponent
        guard name == projectFolder else { return name }
        let parent = folder.deletingLastPathComponent().lastPathComponent
        return parent.isEmpty || parent == "/" ? name : parent
    }
}

/// One markdown file found in a watched folder.
public struct FolderFile: Equatable, Sendable {
    public let contentHash: ContentHash
    public let modifiedAt: Date
}

/// What a watched folder holds. Keys are paths inside the folder.
public struct FolderSnapshot: Equatable, Sendable {
    public let root: URL
    public let files: [String: FolderFile]
    /// Markdown files that could not be vended, and why.
    public let skipped: [String: VendedFileError]
}

/// Finds the markdown in one folder, and remembers it so the next scan reads only what is different.
///
/// It looks in subfolders. It does not look at names that begin with a period, inside packages, or through
/// symbolic links. The folder being scanned may itself begin with a period. Nothing is ever written.
struct FolderScanner {
    static let extensions: Set<String> = ["md", "markdown"]

    /// A file modified this recently may still be being written.
    let settleTime: TimeInterval
    private var known: [String: KnownFile] = [:]

    init(settleTime: TimeInterval) {
        self.settleTime = settleTime
    }

    struct Scan {
        let snapshot: FolderSnapshot
        /// A file was too fresh to trust. It is as it was in the last scan, and another scan is needed.
        let isUnsettled: Bool
    }

    static func accepts(fileName: String) -> Bool {
        extensions.contains((fileName as NSString).pathExtension.lowercased())
    }

    static func isHidden(_ name: some StringProtocol) -> Bool {
        name.hasPrefix(".")
    }

    /// Nil when `root` is not a folder that can be read.
    mutating func scan(_ root: URL, now: Date = Date()) -> Scan? {
        guard Self.isReadableFolder(root),
              let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsPackageDescendants, .producesRelativePathURLs],
                errorHandler: { _, _ in true }
              )
        else { return nil }

        var found: [String: KnownFile] = [:]
        var isUnsettled = false
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if Self.isHidden(name) {
                // This does nothing for a file.
                enumerator.skipDescendants()
                continue
            }
            guard Self.accepts(fileName: name), let stamp = FileStamp(path: url.path) else { continue }
            let path = url.relativePath
            let before = known[path]
            if let before, before.stamp == stamp {
                found[path] = before
                continue
            }
            let age = now.timeIntervalSince(stamp.modifiedAt)
            if (0..<settleTime).contains(age) {
                isUnsettled = true
                found[path] = before
                continue
            }
            if stamp.size == 0, before?.hash == nil {
                // Created and not written yet. The write is another event.
                continue
            }
            do {
                let contents = try FolderFileReader.contents(of: url)
                found[path] = KnownFile(stamp: stamp, outcome: .success(ContentHash(of: contents.markdown)))
            } catch {
                found[path] = KnownFile(stamp: stamp, outcome: .failure(error))
            }
        }
        known = found
        return Scan(snapshot: snapshot(of: root), isUnsettled: isUnsettled)
    }

    private func snapshot(of root: URL) -> FolderSnapshot {
        var files: [String: FolderFile] = [:]
        var skipped: [String: VendedFileError] = [:]
        for (path, file) in known {
            switch file.outcome {
            case .success(let hash):
                files[path] = FolderFile(contentHash: hash, modifiedAt: file.stamp.modifiedAt)
            case .failure(let error):
                skipped[path] = error
            }
        }
        return FolderSnapshot(root: root, files: files, skipped: skipped)
    }

    static func isReadableFolder(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && isDirectory.boolValue
            && FileManager.default.isReadableFile(atPath: url.path)
    }
}

private struct KnownFile {
    let stamp: FileStamp
    let outcome: Result<ContentHash, VendedFileError>

    var hash: ContentHash? { try? outcome.get() }
}

/// Tells one version of a file from another without reading it.
///
/// The change time moves on every write and cannot be set back, so an edit that keeps the size and the
/// modification date is still noticed.
struct FileStamp: Equatable {
    let inode: UInt64
    let size: Int64
    let modifiedAt: Date
    let changedAt: Date

    /// Nil for anything that is not a regular file, including a symbolic link.
    init?(path: String) {
        var status = stat()
        guard lstat(path, &status) == 0, status.st_mode & S_IFMT == S_IFREG else { return nil }
        inode = status.st_ino
        size = status.st_size
        modifiedAt = Self.date(status.st_mtimespec)
        changedAt = Self.date(status.st_ctimespec)
    }

    private static let nanosecondsPerSecond = 1_000_000_000.0

    private static func date(_ time: timespec) -> Date {
        Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / nanosecondsPerSecond)
    }
}

/// Where a watched folder is now. Nil while it is unavailable. The watcher moves it and the readers follow.
final class FolderRoot: Sendable {
    private let stored = Mutex<URL?>(nil)

    var url: URL? {
        get { stored.withLock { $0 } }
        set { stored.withLock { $0 = newValue } }
    }
}

/// Reads one file of a watched folder. The watcher holds the access to that folder.
struct FolderFileReader: VendedFileReader {
    let root: FolderRoot
    let path: String

    func read() throws(VendedFileError) -> VendedFileContents {
        guard let folder = root.url else { throw .unreadable }
        return try Self.contents(of: folder.appending(path: path))
    }

    static func contents(of url: URL) throws(VendedFileError) -> VendedFileContents {
        guard let stamp = FileStamp(path: url.path), let data = try? Data(contentsOf: url) else {
            throw .unreadable
        }
        guard let markdown = String(data: data, encoding: .utf8) else { throw .notUTF8 }
        return VendedFileContents(markdown: markdown, modifiedAt: stamp.modifiedAt)
    }
}

#endif
