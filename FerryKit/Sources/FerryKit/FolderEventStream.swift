#if os(macOS)

import CoreServices
import Foundation

/// One thing FSEvents said happened.
struct FolderEvent: Equatable {
    let path: String
    let flags: Int

    /// The folder, or one it is in, was moved, deleted, or put back.
    var movesRoot: Bool {
        flags & kFSEventStreamEventFlagRootChanged != 0
    }

    /// Whether the markdown under `root` could be different.
    ///
    /// Watching a project's root is allowed, and git, builds, and package managers write there all day.
    /// Those are ignored here so they do not cause a scan.
    func matters(under root: String) -> Bool {
        if movesRoot || flags & Self.unspecific != 0 { return true }
        guard path.hasPrefix(root + "/") else { return true }
        let inside = path.dropFirst(root.count + 1).split(separator: "/")
        guard !inside.contains(where: FolderScanner.isHidden) else { return false }
        if flags & kFSEventStreamEventFlagItemIsDir != 0 {
            return flags & Self.structural != 0
        }
        return inside.last.map { FolderScanner.accepts(fileName: String($0)) } ?? true
    }

    /// Events were dropped or merged, so they name no file.
    private static let unspecific = kFSEventStreamEventFlagMustScanSubDirs
        | kFSEventStreamEventFlagUserDropped
        | kFSEventStreamEventFlagKernelDropped
        | kFSEventStreamEventFlagMount
        | kFSEventStreamEventFlagUnmount

    private static let structural = kFSEventStreamEventFlagItemCreated
        | kFSEventStreamEventFlagItemRemoved
        | kFSEventStreamEventFlagItemRenamed
        | kFSEventStreamEventFlagItemChangeOwner
}

/// File-level FSEvents for one path, delivered on one queue until released.
///
/// The path does not have to exist. The stream then reports when it appears.
final class FolderEventStream {
    private let stream: FSEventStreamRef

    /// `path` must have no symbolic links in it, which is how FSEvents reports paths back.
    init?(
        path: String,
        latency: TimeInterval,
        queue: DispatchQueue,
        handler: @escaping ([FolderEvent]) -> Void
    ) {
        // The stream owns the box and releases it when it is itself deallocated.
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passRetained(HandlerBox(handler)).toOpaque(),
            retain: nil,
            release: { info in
                guard let info else { return }
                Unmanaged<HandlerBox>.fromOpaque(info).release()
            },
            copyDescription: nil
        )
        let flags = kFSEventStreamCreateFlagUseCFTypes
            | kFSEventStreamCreateFlagFileEvents
            | kFSEventStreamCreateFlagWatchRoot
        guard let stream = FSEventStreamCreate(
            nil,
            { _, info, count, paths, flags, _ in
                guard let info else { return }
                let names = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
                let events = zip(names, UnsafeBufferPointer(start: flags, count: count)).map {
                    FolderEvent(path: $0, flags: Int($1))
                }
                Unmanaged<HandlerBox>.fromOpaque(info).takeUnretainedValue().handler(events)
            },
            &context,
            [path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency,
            FSEventStreamCreateFlags(flags)
        ) else { return nil }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}

private final class HandlerBox {
    let handler: ([FolderEvent]) -> Void

    init(_ handler: @escaping ([FolderEvent]) -> Void) {
        self.handler = handler
    }
}

#endif
