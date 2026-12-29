import Foundation

/// Names one watched folder. The Mac mints it when the folder is first watched and keeps it across launches.
public struct WatchedFolderID: Hashable, Sendable, Codable, RawRepresentable {
    public let rawValue: UUID

    public init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// How a document came to be on the Mac's list.
public enum DocumentOrigin: Hashable, Sendable {
    /// Dropped on the window, or picked with Add.
    case dropped
    /// Found in a watched folder. `path` is the file's path inside that folder, ending in its name.
    case folder(id: WatchedFolderID, name: String, path: String)

    /// The subfolder a watched file is in, such as `plans/next`. Nil at the top level, and for a dropped file.
    public var subfolder: String? {
        guard case .folder(_, _, let path) = self, let slash = path.lastIndex(of: "/") else { return nil }
        return String(path[..<slash])
    }
}

extension DocumentOrigin: Codable {
    private enum Kind: String, Codable {
        case dropped
        case folder
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case id
        case name
        case path
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .dropped:
            try container.encode(Kind.dropped, forKey: .kind)
        case .folder(let id, let name, let path):
            try container.encode(Kind.folder, forKey: .kind)
            try container.encode(id, forKey: .id)
            try container.encode(name, forKey: .name)
            try container.encode(path, forKey: .path)
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .dropped:
            self = .dropped
        case .folder:
            self = .folder(
                id: try container.decode(WatchedFolderID.self, forKey: .id),
                name: try container.decode(String.self, forKey: .name),
                path: try container.decode(String.self, forKey: .path)
            )
        }
    }
}
