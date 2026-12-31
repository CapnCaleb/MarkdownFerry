import CoreGraphics

/// Where each cell of a table goes. Arithmetic only: the viewer measures the text and passes the sizes in.
public struct TableGeometry: Equatable, Sendable {
    public let columnWidths: [CGFloat]
    public let rowHeights: [CGFloat]
    /// Each column's leading edge, then the trailing edge of the table.
    private let columnEdges: [CGFloat]
    /// Each row's top, then the bottom of the table.
    private let rowEdges: [CGFloat]

    public init(columnWidths: [CGFloat], rowHeights: [CGFloat]) {
        self.columnWidths = columnWidths
        self.rowHeights = rowHeights
        columnEdges = columnWidths.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1) }
        rowEdges = rowHeights.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1) }
    }

    public var size: CGSize {
        CGSize(width: columnEdges[columnEdges.count - 1], height: rowEdges[rowEdges.count - 1])
    }

    public func rowFrame(_ row: Int) -> CGRect {
        CGRect(x: 0, y: rowEdges[row], width: size.width, height: rowHeights[row])
    }

    public func cellFrame(row: Int, column: Int) -> CGRect {
        CGRect(x: columnEdges[column], y: rowEdges[row], width: columnWidths[column], height: rowHeights[row])
    }

    /// The rows that touch a vertical span, so a long table only needs views for what is near the screen.
    public func rows(from top: CGFloat, to bottom: CGFloat) -> Range<Int> {
        guard bottom > 0, top < size.height, top < bottom else { return 0..<0 }
        // The first row that ends below `top`, and the first that starts at or below `bottom`.
        let first = Self.firstIndex(in: rowEdges.dropFirst()) { $0 > top } - 1
        let end = Self.firstIndex(in: rowEdges.dropLast()) { $0 >= bottom }
        return first..<max(end, first)
    }

    /// Column widths for the space on offer. `natural` is the width of each column's widest cell on one line.
    ///
    /// No column is wider than `maximum` or than the space itself, so a line of a cell can always be read without
    /// scrolling. A longer cell wraps. Space that is left over goes to the columns that wrap, in equal shares.
    /// The widths can add up to more than the space, and then the table scrolls sideways.
    public static func columnWidths(natural: [CGFloat], available: CGFloat, maximum: CGFloat) -> [CGFloat] {
        let limit = min(maximum, available)
        var widths = natural.map { min($0, limit) }
        var spare = available - widths.reduce(0, +)
        guard spare > 0 else { return widths }
        let wrapping = natural.indices.filter { natural[$0] > widths[$0] }.sorted { natural[$0] < natural[$1] }
        for (served, column) in wrapping.enumerated() {
            let share = min(natural[column] - widths[column], spare / CGFloat(wrapping.count - served))
            widths[column] += share
            spare -= share
        }
        return widths
    }

    private static func firstIndex(in edges: ArraySlice<CGFloat>, where matches: (CGFloat) -> Bool) -> Int {
        var low = edges.startIndex
        var high = edges.endIndex
        while low < high {
            let middle = (low + high) / 2
            if matches(edges[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }
}
