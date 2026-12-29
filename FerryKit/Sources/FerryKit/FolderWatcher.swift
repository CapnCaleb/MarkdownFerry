#if os(macOS)

import Darwin
import Foundation

/// Whether a watched folder can be read, and what is in it.
public enum FolderState: Equatable, Sendable {
    case available(FolderSnapshot)
    /// Deleted, in the Trash, or on a volume that is not here. Watching goes on, in case it comes back.
    case unavailable
}

/// How long the watcher waits.
struct FolderWatchTiming: Sendable {
    /// How long FSEvents gathers events before it hands them over.
    var latency: TimeInterval = 0.1
    /// A scan runs once the folder has been quiet this long.
    var quiet: TimeInterval = 0.3
    /// A folder that is never quiet is still scanned this often while it is changing.
    var longest: TimeInterval = 2
    /// A file modified more recently than this is left for one more scan.
    var settle: TimeInterval = 0.25
}

/// Watches one folder and reports what it holds, now and after each change.
///
/// FSEvents drives it. A change starts a one-shot delay, then a scan on a background queue. There is no
/// repeating timer, so a folder nobody touches costs nothing. The folder's sandbox access is held from
/// ``init(bookmark:lastKnownPath:)`` until ``cancel()`` or release.
///
/// ``states`` has one consumer. Each state is complete, so a slow consumer may skip some.
public final class FolderWatcher: Sendable {
    public let states: AsyncStream<FolderState>
    let root = FolderRoot()

    private let queue = DispatchQueue(label: "com.caleb.markdownferry.folderwatch", qos: .utility)
    private let engine: Engine

    /// `lastKnownPath` is watched when the bookmark leads nowhere, so a folder that comes back is noticed.
    public convenience init(bookmark: FolderBookmark, lastKnownPath: String) {
        self.init(bookmark: bookmark, lastKnownPath: lastKnownPath, timing: FolderWatchTiming())
    }

    init(bookmark: FolderBookmark, lastKnownPath: String, timing: FolderWatchTiming) {
        let (stream, continuation) = AsyncStream.makeStream(of: FolderState.self, bufferingPolicy: .bufferingNewest(1))
        states = stream
        engine = Engine(
            bookmark: bookmark,
            path: lastKnownPath,
            root: root,
            timing: timing,
            queue: queue,
            states: continuation
        )
        queue.async { [engine] in engine.locate() }
    }

    /// Finds the folder again if it is not where it was.
    ///
    /// The sandbox hides the folders above this one, so renaming the project sends no event until something in
    /// the folder changes. Call this when someone is looking. It costs one look at the file system.
    public func check() {
        queue.async { [engine] in engine.check() }
    }

    public func cancel() {
        queue.async { [engine] in engine.stop() }
    }

    deinit {
        cancel()
    }
}

/// The watcher's state. Every method runs on its queue.
private final class Engine: @unchecked Sendable {
    private let bookmark: FolderBookmark
    private let root: FolderRoot
    private let timing: FolderWatchTiming
    private let queue: DispatchQueue
    private let states: AsyncStream<FolderState>.Continuation

    private var scanner: FolderScanner
    /// Where the folder is, or was last.
    private var path: String
    private var access: URL?
    private var stream: FolderEventStream?
    private var pending: DispatchWorkItem?
    private var firstUnscannedEvent: DispatchTime?
    private var rootMoved = false
    private var published: FolderState?
    private var stopped = false

    init(
        bookmark: FolderBookmark,
        path: String,
        root: FolderRoot,
        timing: FolderWatchTiming,
        queue: DispatchQueue,
        states: AsyncStream<FolderState>.Continuation
    ) {
        self.bookmark = bookmark
        self.path = path
        self.root = root
        self.timing = timing
        self.queue = queue
        self.states = states
        scanner = FolderScanner(settleTime: timing.settle)
    }

    func check() {
        guard !stopped else { return }
        if let folder = root.url, FolderScanner.isReadableFolder(folder) { return }
        locate()
    }

    /// Finds the folder, watches where it is, and scans it.
    func locate() {
        guard !stopped else { return }
        rootMoved = false
        if let folder = openBookmark() {
            if folder.path != path {
                path = folder.path
                bookmark.renew(for: folder)
            }
            root.url = folder
        } else if let folder = present(URL(filePath: path, directoryHint: .isDirectory)) {
            // Deleted and made again at the same path. The access held for that path still covers it.
            bookmark.renew(for: folder)
            root.url = folder
        } else {
            root.url = nil
        }
        // Watching starts before the scan, so a change during the scan is an event and not a gap.
        watch()
        scan()
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        pending?.cancel()
        pending = nil
        stream = nil
        root.url = nil
        access?.stopAccessingSecurityScopedResource()
        access = nil
        states.finish()
    }

    /// The bookmarked folder with its access started. In the sandbox nothing about it can be read before that.
    private func openBookmark() -> URL? {
        guard let folder = bookmark.resolve() else { return nil }
        let isAccessed = folder.startAccessingSecurityScopedResource()
        guard present(folder) != nil else {
            if isAccessed {
                folder.stopAccessingSecurityScopedResource()
            }
            return nil
        }
        access?.stopAccessingSecurityScopedResource()
        access = isAccessed ? folder : nil
        return folder
    }

    /// `folder`, unless it cannot be read or is in the Trash. A bookmark follows a folder there.
    private func present(_ folder: URL) -> URL? {
        guard FolderScanner.isReadableFolder(folder) else { return nil }
        let isTrashed = folder.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" }
        return isTrashed ? nil : folder
    }

    private func watch() {
        // A stream holds on to the folder that was there when it started, even at the same path. One that is
        // waiting for a missing folder to come back is left waiting.
        guard root.url != nil || stream == nil else { return }
        let real = Self.realPath(path)
        stream = FolderEventStream(path: real, latency: timing.latency, queue: queue) { [weak self] events in
            self?.receive(events, under: real)
        }
    }

    private func receive(_ events: [FolderEvent], under root: String) {
        guard !stopped else { return }
        let relevant = events.filter { $0.matters(under: root) }
        guard !relevant.isEmpty else { return }
        if relevant.contains(where: \.movesRoot) {
            rootMoved = true
        }
        let now = DispatchTime.now()
        let first = firstUnscannedEvent ?? now
        firstUnscannedEvent = first
        schedule(at: min(now + timing.quiet, first + timing.longest))
    }

    private func schedule(at time: DispatchTime) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if rootMoved || root.url == nil {
                locate()
            } else {
                scan()
            }
        }
        pending = work
        queue.asyncAfter(deadline: time, execute: work)
    }

    private func scan() {
        pending?.cancel()
        pending = nil
        firstUnscannedEvent = nil
        guard let folder = root.url, let scan = scanner.scan(folder) else {
            root.url = nil
            publish(.unavailable)
            return
        }
        publish(.available(scan.snapshot))
        if scan.isUnsettled {
            schedule(at: .now() + timing.settle)
        }
    }

    private func publish(_ state: FolderState) {
        guard state != published else { return }
        published = state
        states.yield(state)
    }

    /// `path` as FSEvents reports it. A path that is not there now is used as it is.
    private static func realPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

#endif
