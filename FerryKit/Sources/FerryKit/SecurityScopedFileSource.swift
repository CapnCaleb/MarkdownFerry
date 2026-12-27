#if os(macOS)

import Darwin
import Foundation
import Synchronization
import System

/// A file the user picked, remembered for this session by a security-scoped bookmark.
///
/// The bookmark data stays in memory. The file's text is read from disk on each ``read()``
/// and is not stored. The watch uses file-system events, not a timer: the file for in-place
/// writes, and its parent directory so an atomic save (write aside, then rename into place)
/// is still noticed.
public final class SecurityScopedFileSource: VendedFileSource, Sendable {
    private let fileBookmark: Mutex<Data>
    private let directoryBookmark: Data?
    private let fileName: String

    /// `url` must be readable now. The bookmark is what later reads use.
    public init(url: URL) throws(VendedFileError) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let created: Data
        do {
            created = try url.bookmarkData(
                options: Self.bookmarkOptions,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } catch {
            throw .unreadable
        }
        let directory = url.deletingLastPathComponent()
        directoryBookmark = try? directory.bookmarkData(
            options: Self.bookmarkOptions,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        fileBookmark = Mutex(created)
        fileName = url.lastPathComponent
    }

    public func read() throws(VendedFileError) -> VendedFileContents {
        do {
            return try readFileBookmark()
        } catch VendedFileError.notUTF8 {
            throw .notUTF8
        } catch {
            if let directoryBookmark {
                return try read(directoryBookmark: directoryBookmark)
            }
            throw .unreadable
        }
    }

    public func watch(_ handler: @escaping @Sendable () -> Void) -> any VendedFileWatch {
        let watch = BookmarkFileWatch(
            currentBookmark: { [self] in self.fileBookmark.withLock { $0 } },
            directoryBookmark: directoryBookmark,
            fileName: fileName,
            handler: handler
        )
        watch.start()
        return watch
    }

    private static let bookmarkOptions: URL.BookmarkCreationOptions = [
        .withSecurityScope,
        .securityScopeAllowOnlyReadAccess,
    ]

    private func readFileBookmark() throws(VendedFileError) -> VendedFileContents {
        let data = fileBookmark.withLock { $0 }
        let url = try resolve(data)
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let contents = try contents(of: url)
        if let refreshed = try? url.bookmarkData(
            options: Self.bookmarkOptions,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            fileBookmark.withLock { $0 = refreshed }
        }
        return contents
    }

    private func read(directoryBookmark: Data) throws(VendedFileError) -> VendedFileContents {
        let directory = try resolve(directoryBookmark)
        let accessed = directory.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                directory.stopAccessingSecurityScopedResource()
            }
        }
        return try contents(of: directory.appending(path: fileName))
    }

    private func resolve(_ bookmark: Data) throws(VendedFileError) -> URL {
        do {
            var stale = false
            return try URL(
                resolvingBookmarkData: bookmark,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
        } catch {
            throw .unreadable
        }
    }

    private func contents(of url: URL) throws(VendedFileError) -> VendedFileContents {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw .unreadable
        }
        guard let markdown = String(data: data, encoding: .utf8) else {
            throw .notUTF8
        }
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            ?? Self.unknownModificationDate
        return VendedFileContents(markdown: markdown, modifiedAt: modified)
    }

    /// Used when a file has no modification date, so a later read does not look newer.
    private static let unknownModificationDate = Date(timeIntervalSince1970: 0)
}

/// Watches one bookmarked file until cancelled.
private final class BookmarkFileWatch: VendedFileWatch, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.caleb.markdownferry.filewatch")
    private let currentBookmark: @Sendable () -> Data
    private let directoryBookmark: Data?
    private let fileName: String
    private let handler: @Sendable () -> Void
    private let state = Mutex(WatchState())

    init(
        currentBookmark: @escaping @Sendable () -> Data,
        directoryBookmark: Data?,
        fileName: String,
        handler: @escaping @Sendable () -> Void
    ) {
        self.currentBookmark = currentBookmark
        self.directoryBookmark = directoryBookmark
        self.fileName = fileName
        self.handler = handler
    }

    func start() {
        let fileURL = resolve(currentBookmark())
        let directoryURL = directoryBookmark.flatMap(resolve)
        let fileAccess = fileURL?.startAccessingSecurityScopedResource() ?? false
        let directoryAccess = directoryURL?.startAccessingSecurityScopedResource() ?? false
        state.withLock { state in
            state.fileAccess = fileAccess ? fileURL : nil
            state.directoryAccess = directoryAccess ? directoryURL : nil
        }
        if let path = fileURL?.path {
            arm(path: path, events: Self.fileEvents, kind: .file)
        }
        let directoryPath = directoryURL?.path ?? fileURL?.deletingLastPathComponent().path
        if let directoryPath {
            arm(path: directoryPath, events: Self.directoryEvents, kind: .directory)
        }
    }

    func cancel() {
        let snapshot = state.withLock { state -> WatchSnapshot? in
            if state.cancelled { return nil }
            state.cancelled = true
            let snapshot = WatchSnapshot(
                file: state.file,
                directory: state.directory,
                fileAccess: state.fileAccess,
                directoryAccess: state.directoryAccess
            )
            state.file = nil
            state.directory = nil
            state.fileAccess = nil
            state.directoryAccess = nil
            return snapshot
        }
        guard let snapshot else { return }
        snapshot.file?.source.cancel()
        snapshot.directory?.source.cancel()
        snapshot.fileAccess?.stopAccessingSecurityScopedResource()
        snapshot.directoryAccess?.stopAccessingSecurityScopedResource()
    }

    deinit {
        cancel()
    }

    private func arm(path: String, events: DispatchSource.FileSystemEvent, kind: WatchKind) {
        let cancelled = state.withLock { $0.cancelled }
        guard !cancelled else { return }
        let descriptor: FileDescriptor
        do {
            descriptor = try FileDescriptor.open(FilePath(path), .readOnly, options: [.eventOnly, .closeOnExec])
        } catch {
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor.rawValue,
            eventMask: events,
            queue: queue
        )
        let watched = WatchedDescriptor(source: source)
        source.setEventHandler { [weak self, weak source] in
            guard let self, let source else { return }
            let fired = source.data
            self.handler()
            if kind == .file, fired.contains(.delete) || fired.contains(.rename) {
                self.rearmFile()
            }
        }
        let raw = descriptor.rawValue
        source.setCancelHandler {
            _ = Darwin.close(raw)
        }
        let decision = state.withLock { state -> ArmDecision in
            if state.cancelled { return .aborted }
            switch kind {
            case .file:
                let previous = state.file
                state.file = watched
                return .armed(previous: previous)
            case .directory:
                let previous = state.directory
                state.directory = watched
                return .armed(previous: previous)
            }
        }
        switch decision {
        case .aborted:
            // A suspended source does not run its cancel handler, which is what closes the descriptor.
            source.cancel()
            source.resume()
        case .armed(let previous):
            previous?.source.cancel()
            source.resume()
        }
    }

    private func rearmFile() {
        guard let path = resolve(currentBookmark())?.path else { return }
        arm(path: path, events: Self.fileEvents, kind: .file)
    }

    /// Built at the call so the mask is not a stored global of a non-Sendable option set.
    private static var fileEvents: DispatchSource.FileSystemEvent {
        [.write, .extend, .delete, .rename, .link]
    }

    private static var directoryEvents: DispatchSource.FileSystemEvent {
        [.write, .rename, .delete]
    }

    private func resolve(_ bookmark: Data) -> URL? {
        var stale = false
        return try? URL(
            resolvingBookmarkData: bookmark,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
    }
}

private enum WatchKind {
    case file
    case directory
}

private enum ArmDecision {
    case aborted
    case armed(previous: WatchedDescriptor?)
}

private struct WatchState {
    var file: WatchedDescriptor?
    var directory: WatchedDescriptor?
    var fileAccess: URL?
    var directoryAccess: URL?
    var cancelled = false
}

private struct WatchSnapshot {
    var file: WatchedDescriptor?
    var directory: WatchedDescriptor?
    var fileAccess: URL?
    var directoryAccess: URL?
}

/// The dispatch source for one watched descriptor. Its cancel handler closes the descriptor.
private final class WatchedDescriptor: @unchecked Sendable {
    let source: DispatchSourceFileSystemObject

    init(source: DispatchSourceFileSystemObject) {
        self.source = source
    }
}

#endif
