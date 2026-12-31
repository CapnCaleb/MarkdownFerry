import FerryKit
import Testing
import UIKit
@testable import MarkdownFerry

private let wide = """
Before.

| Step | What happens | Where | Notes | Count |
| ---: | :--- | :---: | --- | ---: |
| 1 | \(String(repeating: "A long cell that wraps. ", count: 12)) | `Code.swift` | **bold** and [link](https://example.com) | 10 |
| 2 | Short | *middle* | \(String(repeating: "More words here ", count: 8)) | 2 |

## After

The text after the table.
"""

private func table(in markdown: String) throws -> RenderedTable {
    let runs = RenderedMarkdown(markdown: markdown, theme: .standard).content.runs
    return try #require(runs.compactMap { $0[RenderedTableAttribute.self] }.first)
}

private func rows(_ count: Int) -> String {
    "| N | Name |\n| --- | --- |\n" + (1...count).map { "| \($0) | Row \($0) |" }.joined(separator: "\n")
}

@Test
@MainActor
func aWideTableScrollsSidewaysWithTheTextBelowIt() throws {
    let reader = try hostedReader(markdown: wide, theme: .gridglow)
    let block = try #require(firstSubview(of: TableBlockView.self, in: reader.textView))
    block.layoutIfNeeded()
    let column = reader.textView.bounds.width - ViewerLayout.padding * 2
    #expect(abs(block.bounds.width - column) <= 1)
    #expect(block.scrollView.contentSize.width > block.scrollView.bounds.width)
    #expect(block.scrollView.contentSize.height <= block.scrollView.bounds.height + 1)
    #expect(block.grid.rows.count == 3)

    let blockFragment = try fragmentFrame(of: "\u{FFFC}", in: reader.textView)
    let afterFragment = try fragmentFrame(of: "After", in: reader.textView)
    #expect(blockFragment.height >= block.bounds.height)
    #expect(afterFragment.minY >= blockFragment.maxY)
}

/// Every cell's text fits the room it was given, in its column and on its row, at each width.
@Test(arguments: [408, 900, 200] as [CGFloat])
@MainActor
func noCellIsCutOff(width: CGFloat) throws {
    let content = TableContent(table: try table(in: wide), theme: .paper)
    let grid = TableGridView(content: content)
    let geometry = content.geometry(width: width)
    grid.frame = CGRect(origin: .zero, size: geometry.size)
    grid.geometry = geometry
    let window = try hostWindow(grid)
    grid.show(rows: grid.bounds)
    window.layoutIfNeeded()
    #expect(geometry.columnWidths.allSatisfy { $0 <= width })
    for row in grid.rows.values {
        for cell in row.cells {
            let manager = try #require(cell.textLayoutManager)
            manager.ensureLayout(for: manager.documentRange)
            #expect(manager.usageBoundsForTextContainer.height <= cell.bounds.height + 0.5, "\(cell.text ?? "")")
            #expect(manager.usageBoundsForTextContainer.width <= cell.bounds.width + 0.5, "\(cell.text ?? "")")
        }
    }
}

@Test
@MainActor
func cellsAreAlignedAndStyled() throws {
    let content = TableContent(table: try table(in: wide), theme: .gridglow)
    func attribute<Value>(_ key: NSAttributedString.Key, row: Int, column: Int) -> Value? {
        content.cells[row][column].attribute(key, at: 0, effectiveRange: nil) as? Value
    }
    let alignments = (0..<5).map { (attribute(.paragraphStyle, row: 1, column: $0) as NSParagraphStyle?)?.alignment }
    #expect(alignments == [.right, .left, .center, .natural, .right])
    let header: UIFont? = attribute(.font, row: 0, column: 1)
    let body: UIFont? = attribute(.font, row: 2, column: 1)
    #expect(header?.fontDescriptor.symbolicTraits.contains(.traitBold) == true)
    #expect(body?.fontDescriptor.symbolicTraits.contains(.traitBold) == false)
}

@Test
@MainActor
func aSelectionInACellClipsAndASelectionOverTheTableQuotesIt() throws {
    let reader = try hostedReader(markdown: wide, theme: .standard)
    var clipped: [[ReviewQuote]] = []
    reader.textView.selectionActions = [
        SelectionMenuAction(title: "Clip", systemImage: ReviewSymbol.clip) { clipped.append($0) },
    ]
    let block = try #require(firstSubview(of: TableBlockView.self, in: reader.textView))
    block.layoutIfNeeded()
    let cell = try #require(block.grid.rows[2]?.cells[1])
    #expect(!cell.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil))
    let range = NSRange(location: 0, length: 5)
    let menu = try #require(cell.delegate?.textView?(
        cell, editMenuForTextInRanges: [NSValue(range: range)], suggestedActions: []
    ))
    try #require(menu.children.first as? UIAction).performWithSender(nil, target: nil)
    #expect(clipped == [[.prose("Short")]])

    let drawn = DocumentTextDrawing.attributedString(
        from: RenderedMarkdown(markdown: "A\n\n| X |\n| --- |\n| y |\n\nB", theme: .standard), theme: .standard
    )
    let all = DocumentTextDrawing.quotes(from: drawn, range: NSRange(location: 0, length: drawn.length))
    #expect(all == [.prose("A"), .prose("| X |\n| --- |\n| y |"), .prose("B")])
}

@Test
@MainActor
func theCornerButtonOpensTheTable() throws {
    var opened: [RenderedTable] = []
    let reader = try hostedReader(markdown: wide, theme: .standard, onOpenTable: { opened.append($0) })
    let block = try #require(firstSubview(of: TableBlockView.self, in: reader.textView))
    block.layoutIfNeeded()
    block.openButton.sendActions(for: .primaryActionTriggered)
    #expect(opened == [try table(in: wide)])
    #expect(block.openButton.point(inside: CGPoint(x: 22, y: 40), with: nil))
    #expect(block.bounds.contains(block.openButton.frame))
}

/// A table of a thousand rows has views for the screen it is on, and takes them along as the document scrolls.
@Test
@MainActor
func aLongTableOnlyHasViewsNearTheScreen() throws {
    let reader = try hostedReader(markdown: rows(1000) + "\n\n## After\n\nThe end.", theme: .standard)
    let block = try #require(firstSubview(of: TableBlockView.self, in: reader.textView))
    block.layoutIfNeeded()
    #expect(block.grid.rows.keys.contains(0))
    #expect(block.grid.rows.count < 100)

    // A drag is what lets go of the top. Without it the reader is put back there.
    reader.coordinator.scrollViewWillBeginDragging(reader.textView)
    reader.textView.contentOffset.y = 20_000
    reader.textView.layoutIfNeeded()
    #expect(!block.grid.rows.keys.contains(0))
    #expect(!block.grid.rows.isEmpty)
    #expect(block.grid.rows.count < 100)
    let visible = block.grid.convert(reader.textView.bounds, from: reader.textView)
    let covered = block.grid.rows.values.map(\.frame).reduce(CGRect.null) { $0.union($1) }
    #expect(covered.minY <= visible.minY)
    #expect(covered.maxY >= visible.maxY)

    let anchor = try #require(reader.rendered.outline.first?.anchor)
    reader.coordinator.noteJump(generation: 1, anchor: anchor)
    reader.coordinator.applyPending(in: reader.textView)
    reader.textView.layoutIfNeeded()
    let heading = try fragmentFrame(of: "After", in: reader.textView)
    #expect(heading.minY > block.bounds.height)
    #expect(reader.textView.bounds.intersects(heading.offsetBy(dx: 0, dy: ViewerLayout.padding)))
}

@Test
@MainActor
func voiceOverReadsEachCellWithItsHeaders() throws {
    let content = TableContent(table: try table(in: wide), theme: .standard)
    let grid = TableGridView(content: content)
    grid.geometry = content.geometry(width: 408)
    #expect(grid.accessibilityRowCount() == 3)
    #expect(grid.accessibilityColumnCount() == 5)
    #expect(grid.accessibilityElements?.count == 15)
    func cell(_ element: (any UIAccessibilityContainerDataTableCell)?) -> TableCellElement? { element as? TableCellElement }
    let middle = try #require(cell(grid.accessibilityDataTableCellElement(forRow: 2, column: 2)))
    #expect(middle.accessibilityLabel == "middle")
    #expect(middle.accessibilityFrameInContainerSpace == grid.geometry.cellFrame(row: 2, column: 2))
    #expect(cell(grid.accessibilityHeaderElements(forColumn: 2)?.first)?.accessibilityLabel == "Where")
    #expect(cell(grid.accessibilityHeaderElements(forRow: 2)?.first)?.accessibilityLabel == "2")
    #expect(cell(grid.accessibilityDataTableCellElement(forRow: 1, column: 3))?.accessibilityTraits == .link)
    #expect(grid.accessibilityDataTableCellElement(forRow: 3, column: 0) == nil)
}

@Test
@MainActor
func aFullScreenTableOpensAtItsOwnSizeAndZoomsOutToFit() throws {
    let view = TableScrollView(content: TableContent(table: try table(in: wide), theme: .gridglow))
    view.frame = CGRect(x: 0, y: 0, width: 440, height: 956)
    let window = try hostWindow(view)
    #expect(view.zoomScale == 1)
    #expect(view.contentOffset == CGPoint(x: -view.contentInset.left, y: -view.contentInset.top))
    #expect(view.minimumZoomScale < 1)
    #expect(view.maximumZoomScale >= 4)
    #expect(view.contentSize.width > view.bounds.width)

    view.setZoomScale(view.minimumZoomScale, animated: false)
    #expect(view.contentSize.width <= view.bounds.width)
    view.setZoomScale(2, animated: false)
    view.scrollViewDidEndZooming(view, with: view.grid, atScale: 2)
    let cell = try #require(view.grid.rows[0]?.cells.first)
    #expect(cell.contentScaleFactor == view.traitCollection.displayScale * 2)

    // Turned on its side, the zoom the reader chose stays, and the columns use the new width.
    let portrait = view.grid.geometry
    window.frame = CGRect(x: 0, y: 0, width: 956, height: 440)
    view.frame = window.bounds
    view.layoutIfNeeded()
    #expect(view.zoomScale == 2)
    #expect(view.grid.geometry != portrait)
    #expect(abs(view.contentSize.width - view.grid.geometry.size.width * 2) < 1)
}

@Test
@MainActor
func aTableViewReleases() throws {
    weak var weakGrid: TableGridView?
    try autoreleasepool {
        let content = TableContent(table: try table(in: wide), theme: .standard)
        let grid = TableGridView(content: content)
        grid.geometry = content.geometry(width: 408)
        grid.show(rows: CGRect(origin: .zero, size: grid.geometry.size))
        #expect(grid.accessibilityElements?.isEmpty == false)
        weakGrid = grid
    }
    #expect(weakGrid == nil)
}

@MainActor
private func hostWindow(_ view: UIView) throws -> UIWindow {
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = view.frame
    window.addSubview(view)
    window.isHidden = false
    window.layoutIfNeeded()
    return window
}
