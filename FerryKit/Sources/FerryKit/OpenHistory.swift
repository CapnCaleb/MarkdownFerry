import Foundation

/// One document the reader opened, named and dated. The text is not here.
public struct OpenHistoryEntry: Codable, Equatable, Sendable, Identifiable {
    public var fileName: String
    public var computerName: String
    public var openedAt: Date

    public var id: ID {
        ID(computerName: computerName, fileName: fileName)
    }

    public struct ID: Hashable, Sendable {
        public var computerName: String
        public var fileName: String

        public init(computerName: String, fileName: String) {
            self.computerName = computerName
            self.fileName = fileName
        }
    }

    public init(fileName: String, computerName: String, openedAt: Date) {
        self.fileName = fileName
        self.computerName = computerName
        self.openedAt = openedAt
    }

    private enum CodingKeys: String, CodingKey {
        case fileName
        case computerName
        case openedAt
    }
}

/// One computer's names, newest open first.
public struct OpenHistorySection: Equatable, Sendable, Identifiable {
    public var computerName: String
    public var entries: [OpenHistoryEntry]

    public var id: String { computerName }

    public init(computerName: String, entries: [OpenHistoryEntry]) {
        self.computerName = computerName
        self.entries = entries
    }
}

/// The names of documents that were opened, and nothing else.
///
/// One row per computer and file name. Sections follow the newest open in each
/// computer. Rows follow the open date. A shared date keeps names in ascending
/// order so the list does not jump. There is no other sort.
public struct OpenHistory: Equatable, Sendable {
    public private(set) var entries: [OpenHistoryEntry]

    public init(entries: [OpenHistoryEntry] = []) {
        self.entries = Self.canonical(entries)
    }

    public var isEmpty: Bool { entries.isEmpty }

    /// Remembers this open. The same file name on the same computer replaces its date.
    public mutating func record(fileName: String, computerName: String, openedAt: Date) {
        let entry = OpenHistoryEntry(
            fileName: fileName,
            computerName: computerName,
            openedAt: openedAt
        )
        entries.removeAll { $0.id == entry.id }
        entries.append(entry)
        entries = Self.sorted(entries)
    }

    public mutating func delete(computerName: String, fileName: String) {
        entries.removeAll { $0.computerName == computerName && $0.fileName == fileName }
    }

    public mutating func clear() {
        entries = []
    }

    /// Newest computer first, then newest file first.
    ///
    /// Pass a computer name to keep that section. An unknown name is an empty list.
    /// Nil is every computer.
    public func sections(computerName filter: String? = nil) -> [OpenHistorySection] {
        var grouped: [String: [OpenHistoryEntry]] = [:]
        var order: [String] = []
        for entry in entries where filter == nil || entry.computerName == filter {
            if grouped[entry.computerName] == nil {
                order.append(entry.computerName)
            }
            grouped[entry.computerName, default: []].append(entry)
        }
        return order.map { name in
            OpenHistorySection(computerName: name, entries: grouped[name] ?? [])
        }
    }

    /// Computers that have a row, newest open first.
    public var computerNames: [String] {
        sections().map(\.computerName)
    }

    /// The filter to show. Nil is all computers. A computer with no rows is nil.
    public func activeFilter(_ filter: String?) -> String? {
        guard let filter, computerNames.contains(filter) else { return nil }
        return filter
    }

    private static func canonical(_ entries: [OpenHistoryEntry]) -> [OpenHistoryEntry] {
        var newest: [OpenHistoryEntry.ID: OpenHistoryEntry] = [:]
        for entry in entries {
            if let existing = newest[entry.id], existing.openedAt > entry.openedAt {
                continue
            }
            newest[entry.id] = entry
        }
        return sorted(Array(newest.values))
    }

    private static func sorted(_ entries: [OpenHistoryEntry]) -> [OpenHistoryEntry] {
        entries.sorted { lhs, rhs in
            if lhs.openedAt != rhs.openedAt {
                return lhs.openedAt > rhs.openedAt
            }
            if lhs.computerName != rhs.computerName {
                return lhs.computerName < rhs.computerName
            }
            return lhs.fileName < rhs.fileName
        }
    }
}
