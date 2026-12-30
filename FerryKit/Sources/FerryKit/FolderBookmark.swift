#if os(macOS)

import Foundation
import Synchronization

/// A folder the user chose, remembered by a security-scoped bookmark that survives a relaunch.
///
/// A watched folder's bookmark allows reading only, so nothing this app does can write into it.
public final class FolderBookmark: Sendable {
    public enum Access: Sendable {
        case readOnly
        /// For the reviews folder, the only one this app writes in.
        case readWrite
    }

    private let access: Access
    private let stored: Mutex<Data>

    /// The bytes to save. They change when the bookmark is renewed.
    public var data: Data { stored.withLock { $0 } }

    /// `url` must be readable now.
    public init(url: URL, access: Access = .readOnly) throws(VendedFileError) {
        guard let data = Self.bookmark(for: url, access: access) else { throw .unreadable }
        self.access = access
        stored = Mutex(data)
    }

    /// A bookmark saved earlier. It may no longer lead anywhere.
    public init(data: Data, access: Access = .readOnly) {
        self.access = access
        stored = Mutex(data)
    }

    /// Finds the folder and holds its sandbox access. Nil when it is gone, in the Trash, or on a volume that is not here.
    public func open() -> FolderAccess? {
        resolve().flatMap(FolderAccess.init)
    }

    /// The folder's present location, following a move. Nil when it is gone or its volume is not here.
    ///
    /// Nothing is mounted and nobody is asked, because this runs without anyone at the window.
    func resolve() -> URL? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope, .withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }
        if isStale {
            renew(for: url)
        }
        return url
    }

    /// Points the bookmark at `url`. A bookmark that cannot be made leaves the old one.
    public func renew(for url: URL) {
        guard let data = Self.bookmark(for: url, access: access) else { return }
        stored.withLock { $0 = data }
    }

    private static func bookmark(for url: URL, access: Access) -> Data? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try? url.bookmarkData(
            options: access == .readOnly ? [.withSecurityScope, .securityScopeAllowOnlyReadAccess] : .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }
}

/// A folder that is there, with its sandbox access held until this is released.
public final class FolderAccess: Sendable {
    public let url: URL
    private let isAccessed: Bool

    /// In the sandbox nothing about the folder can be read before its access starts.
    init?(_ url: URL) {
        self.url = url
        isAccessed = url.startAccessingSecurityScopedResource()
        // Failing here still runs `deinit`, which ends the access.
        guard Self.isPresent(url) else { return nil }
    }

    deinit {
        if isAccessed {
            url.stopAccessingSecurityScopedResource()
        }
    }

    /// Whether `folder` can be read and is not in the Trash. A bookmark follows a folder there.
    static func isPresent(_ folder: URL) -> Bool {
        guard FolderScanner.isReadableFolder(folder) else { return false }
        return !folder.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" }
    }
}

#endif
