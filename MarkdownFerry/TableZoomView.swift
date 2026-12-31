import FerryKit
import SwiftUI
import UIKit

/// A table the reader opened.
struct OpenedTable: Identifiable {
    let id = UUID()
    var table: RenderedTable
}

/// One table filling the screen. It scrolls both ways and pinches to zoom, and its text can still be clipped.
///
/// A double-tap selects a word, as it does in the document, so it does not zoom here.
struct TableZoomView: View {
    var opened: OpenedTable
    var theme: DocumentTheme
    var chrome: ReadingChrome
    var selectionActions: [SelectionMenuAction]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var clipCount = 0

    var body: some View {
        ZoomCover(
            title: "Table",
            canvas: DocumentTextDrawing.uiColor(theme.background),
            colorScheme: readingColorScheme(chrome)
        ) {
            TableCanvas(table: opened.table, theme: theme, chrome: chrome, selectionActions: selectionActions.map(counted))
                // The text is measured in the size it opened with. Another size is another table.
                .id(dynamicTypeSize)
                .clipConfirmation(trigger: clipCount)
        }
    }

    private func counted(_ action: SelectionMenuAction) -> SelectionMenuAction {
        SelectionMenuAction(title: action.title, systemImage: action.systemImage) { quotes in
            action.handler(quotes)
            clipCount += 1
        }
    }
}

private struct TableCanvas: UIViewRepresentable {
    var table: RenderedTable
    var theme: DocumentTheme
    var chrome: ReadingChrome
    var selectionActions: [SelectionMenuAction]

    func makeUIView(context: Context) -> TableScrollView {
        let view = TableScrollView(content: TableContent(table: table, theme: theme))
        view.backgroundColor = DocumentTextDrawing.uiColor(theme.background)
        DocumentTextDrawing.applyChrome(chrome, theme: theme, to: view)
        return view
    }

    func updateUIView(_ view: TableScrollView, context: Context) {
        let actions = selectionActions
        view.grid.selectionActions = { actions }
    }
}

/// Opens at the size the table has in the document, at its first cell. Zooming out stops when all of it is on screen.
final class TableScrollView: ZoomingScrollView {
    let grid: TableGridView
    private let content: TableContent

    init(content: TableContent) {
        self.content = content
        grid = TableGridView(content: content)
        super.init(grid, limits: Limits(largestFit: 1, opensFitted: false))
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func laidOutSize(for area: CGSize) -> CGSize {
        grid.geometry = content.geometry(width: area.width)
        return grid.geometry.size
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        grid.show(rows: grid.convert(bounds, from: self))
    }

    override func didFit() {
        sharpen()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        sharpen()
    }

    /// Redraws the text for the zoom it has settled at. While the fingers move, the picture is stretched.
    private func sharpen() {
        grid.textScale = traitCollection.displayScale * max(zoomScale, 1)
    }
}
