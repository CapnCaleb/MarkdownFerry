#if os(macOS)

import Foundation
import Synchronization

/// A folder the user chose, remembered by a security-scoped bookmark that survives a relaunch.
///
/// The bookmark allows reading only, so nothing this app does can write into the folder.
public final class FolderBookmark: Sendable {
    private let stored: Mutex<Data>

    /// The bytes to save. They change when the bookmark is renewed.
    public var data: Data { stored.withLock { $0 } }

    /// `url` must be readable now.
    public init(url: URL) throws(VendedFileError) {
        guard let data = Self.bookmark(for: url) else { throw .unreadable }
        stored = Mutex(data)
    }

    /// A bookmark saved earlier. It may no longer lead anywhere.
    public init(data: Data) {
        stored = Mutex(data)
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
    func renew(for url: URL) {
        guard let data = Self.bookmark(for: url) else { return }
        stored.withLock { $0 = data }
    }

    private static func bookmark(for url: URL) -> Data? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try? url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }
}

#endif
