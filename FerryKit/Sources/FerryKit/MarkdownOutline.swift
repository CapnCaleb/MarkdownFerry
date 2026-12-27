import Foundation

/// Identity of one heading in a document. ``occurrence`` separates two headings with the same level and title. The first is 0.
public struct HeadingAnchor: Hashable, Sendable {
    public var level: Int
    public var title: String
    public var occurrence: Int

    public init(level: Int, title: String, occurrence: Int) {
        self.level = level
        self.title = title
        self.occurrence = occurrence
    }
}

/// One heading in the rendered document, in UTF-16 offsets of ``RenderedMarkdown/plainText``.
public struct MarkdownHeading: Identifiable, Hashable, Sendable {
    public var anchor: HeadingAnchor
    public var utf16Location: Int
    public var utf16Length: Int

    public init(anchor: HeadingAnchor, utf16Location: Int, utf16Length: Int) {
        self.anchor = anchor
        self.utf16Location = utf16Location
        self.utf16Length = utf16Length
    }

    public var id: HeadingAnchor { anchor }
    public var level: Int { anchor.level }
    public var title: String { anchor.title }
}

/// Where the reader was, named by heading so a reload can find it again after the bytes move.
public struct ReadingPlace: Hashable, Sendable {
    public var anchor: HeadingAnchor
    /// Index in the outline at the time the place was taken. Used when ``anchor`` is gone.
    public var index: Int

    public init(anchor: HeadingAnchor, index: Int) {
        self.anchor = anchor
        self.index = index
    }
}

extension Array where Element == MarkdownHeading {
    /// The last heading that starts at or before `offset`. Nil when `offset` is above the first heading.
    public func place(atUTF16 offset: Int) -> ReadingPlace? {
        var found: (Int, MarkdownHeading)?
        for (index, heading) in enumerated() {
            if heading.utf16Location <= offset {
                found = (index, heading)
            } else {
                break
            }
        }
        guard let found else { return nil }
        return ReadingPlace(anchor: found.1.anchor, index: found.0)
    }

    /// The heading for `place`. The anchor wins. A missing anchor uses `place.index`, clamped to this outline.
    public func heading(for place: ReadingPlace) -> MarkdownHeading? {
        if let exact = first(where: { $0.anchor == place.anchor }) {
            return exact
        }
        guard !isEmpty else { return nil }
        let index: Int
        if place.index < 0 {
            index = 0
        } else if place.index >= count {
            index = count - 1
        } else {
            index = place.index
        }
        return self[index]
    }
}
