import Foundation

/// A GFM table: a header row, the rows under it, and how each column is aligned.
///
/// Every row has one cell for each column. A cell's text carries ``MarkdownPresentation`` and links, like the document's.
public struct RenderedTable: Hashable, Sendable {
    public enum Alignment: Hashable, Sendable {
        /// The markdown does not say, so the text's own direction decides.
        case natural
        case left
        case center
        case right
    }

    public var columns: [Alignment]
    public var header: [AttributedString]
    public var rows: [[AttributedString]]

    /// Rows are filled or cut to the number of columns.
    public init(columns: [Alignment], header: [AttributedString], rows: [[AttributedString]]) {
        let count = max(columns.count, header.count)
        func fitted(_ cells: [AttributedString]) -> [AttributedString] {
            Array(cells.prefix(count)) + Array(repeating: AttributedString(), count: max(count - cells.count, 0))
        }
        self.columns = columns + Array(repeating: .natural, count: count - columns.count)
        self.header = fitted(header)
        self.rows = rows.map(fitted)
    }

    /// The table as the reader sees it, in markdown, so a clip of the document quotes a table that is still one.
    public var markdown: String {
        let rule = columns.map { alignment in
            switch alignment {
            case .natural: "---"
            case .left: ":---"
            case .center: ":---:"
            case .right: "---:"
            }
        }
        return ([Self.line(header.map(Self.cell)), Self.line(rule)] + rows.map { Self.line($0.map(Self.cell)) })
            .joined(separator: "\n")
    }

    private static func line(_ cells: [String]) -> String {
        "| " + cells.joined(separator: " | ") + " |"
    }

    private static func cell(_ text: AttributedString) -> String {
        String(text.characters)
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\n", with: " ")
    }
}

/// Attribute key for a ``RenderedTable`` on the one character that stands in for it.
public struct RenderedTableAttribute: AttributedStringKey, Sendable {
    public typealias Value = RenderedTable
    public static let name = "com.caleb.markdownferry.table"
    public static let inherited = false
}
