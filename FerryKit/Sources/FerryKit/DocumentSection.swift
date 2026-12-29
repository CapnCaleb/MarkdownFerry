import Foundation

/// One group in the viewer's list of a Mac's documents: a watched folder, or the files dropped by hand.
public struct DocumentSection: Identifiable, Equatable, Sendable {
    public enum ID: Hashable, Sendable {
        case folder(WatchedFolderID)
        case dropped
    }

    public static let droppedTitle = "Dropped Files"

    public let id: ID
    public let title: String
    public let documents: [DocumentListing]

    /// Watched folders by name, then the dropped files. A group with no documents has no section.
    ///
    /// A folder's documents are newest modified first. Dropped files keep the order the Mac sent.
    /// Two folders can share a name, so their ids settle the order and it never depends on arrival.
    public static func sections(for listings: [DocumentListing]) -> [DocumentSection] {
        var dropped: [DocumentListing] = []
        var folders: [WatchedFolderID: (name: String, documents: [DocumentListing])] = [:]
        for listing in listings {
            switch listing.origin {
            case .dropped:
                dropped.append(listing)
            case .folder(let id, let name, _):
                folders[id, default: (name, [])].documents.append(listing)
            }
        }
        var sections = folders.map { id, folder in
            DocumentSection(id: .folder(id), title: folder.name, documents: folder.documents.sorted(by: isNewer))
        }
        sections.sort(by: precedes)
        if !dropped.isEmpty {
            sections.append(DocumentSection(id: .dropped, title: droppedTitle, documents: dropped))
        }
        return sections
    }

    /// Files saved at the same moment are in path order, so equal dates do not shuffle.
    private static func isNewer(_ lhs: DocumentListing, _ rhs: DocumentListing) -> Bool {
        if lhs.modifiedAt != rhs.modifiedAt { return lhs.modifiedAt > rhs.modifiedAt }
        return path(lhs) < path(rhs)
    }

    private static func path(_ listing: DocumentListing) -> String {
        guard case .folder(_, _, let path) = listing.origin else { return listing.displayName }
        return path
    }

    private static func precedes(_ lhs: DocumentSection, _ rhs: DocumentSection) -> Bool {
        switch lhs.title.localizedStandardCompare(rhs.title) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: key(lhs) < key(rhs)
        }
    }

    private static func key(_ section: DocumentSection) -> String {
        guard case .folder(let id) = section.id else { return "" }
        return id.rawValue.uuidString
    }
}
