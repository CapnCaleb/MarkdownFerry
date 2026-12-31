import FerryKit
import UIKit

/// A table's text in a theme's fonts and colors, measured once. A new width only measures the cells that wrap.
final class TableContent {
    let table: RenderedTable
    let theme: DocumentTheme
    /// The header is row 0.
    let cells: [[NSAttributedString]]
    /// Each cell on one line, without its padding.
    private let naturalSizes: [[CGSize]]
    private let measurer = CellMeasurer()
    private var laidOut: (width: CGFloat, geometry: TableGeometry)?

    init(table: RenderedTable, theme: DocumentTheme) {
        self.table = table
        self.theme = theme
        let measurer = measurer
        var sizes: [[CGSize]] = []
        cells = ([table.header] + table.rows).map { row in
            var rowSizes: [CGSize] = []
            let texts = zip(row, table.columns).map { cell, alignment in
                let text = DocumentTextDrawing.attributedString(from: cell, theme: theme)
                // Measured before it is aligned. A centered line in endless space is somewhere in the middle of it.
                rowSizes.append(measurer.size(of: text, width: CellMeasurer.endless))
                return Self.aligned(text, alignment)
            }
            sizes.append(rowSizes)
            return texts
        }
        naturalSizes = sizes
    }

    /// Where the cells go in `width` points. A table that needs more is wider than that.
    func geometry(width: CGFloat) -> TableGeometry {
        if let laidOut, laidOut.width == width { return laidOut.geometry }
        let padding = ViewerLayout.tableCellPadding
        let columns = TableGeometry.columnWidths(
            natural: table.columns.indices.map { column in
                (naturalSizes.map { $0[column].width }.max() ?? 0) + padding.width * 2
            },
            available: width,
            maximum: UIFontMetrics(forTextStyle: .body).scaledValue(for: ViewerLayout.tableColumnMaximum)
        )
        let rows = cells.indices.map { row in
            let heights = columns.indices.map { column in
                let inner = columns[column] - padding.width * 2
                let natural = naturalSizes[row][column]
                return natural.width <= inner ? natural.height : measurer.size(of: cells[row][column], width: inner).height
            }
            return (heights.max() ?? 0) + padding.height * 2
        }
        let geometry = TableGeometry(columnWidths: columns, rowHeights: rows)
        laidOut = (width, geometry)
        return geometry
    }

    private static func aligned(_ text: NSAttributedString, _ alignment: RenderedTable.Alignment) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: text)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.alignment = switch alignment {
        case .natural: .natural
        case .left: .left
        case .center: .center
        case .right: .right
        }
        result.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: result.length))
        return result
    }
}

/// Measures with TextKit 2, which is what the cells are drawn with. Other ways of measuring leave out font leading.
private final class CellMeasurer {
    static let endless: CGFloat = 100_000

    private let storage = NSTextContentStorage()
    private let manager = NSTextLayoutManager()
    private let container = NSTextContainer()
    private let emptyLine = ceil(UIFont.preferredFont(forTextStyle: .body).lineHeight)

    init() {
        container.lineFragmentPadding = 0
        manager.textContainer = container
        storage.addTextLayoutManager(manager)
    }

    func size(of text: NSAttributedString, width: CGFloat) -> CGSize {
        guard text.length > 0 else { return CGSize(width: 0, height: emptyLine) }
        container.size = CGSize(width: width, height: 0)
        storage.attributedString = text
        manager.ensureLayout(for: manager.documentRange)
        let used = manager.usageBoundsForTextContainer
        return CGSize(width: ceil(used.width), height: ceil(used.height))
    }
}

/// One table in the document.
final class TableAttachment: HostedBlockAttachment {
    let content: TableContent
    private let descent: CGFloat

    init(table: RenderedTable, theme: DocumentTheme) {
        content = TableContent(table: table, theme: theme)
        descent = UIFont.preferredFont(forTextStyle: theme.bodyStyle.uiTextStyle).descender
        super.init(source: table.markdown, language: nil)
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// A clip that runs over the table quotes it as a table, not as code.
    override var quote: ReviewQuote { .prose(source) }

    override func layoutBounds(proposedWidth: CGFloat) -> CGRect {
        let width = max(proposedWidth, 1)
        let height = ViewerLayout.tableControlHeight + content.geometry(width: width).size.height
        return CGRect(x: 0, y: descent, width: width, height: ceil(height))
    }

    override func makeView() -> UIView {
        TableBlockView(content: content)
    }
}

/// The table in a sideways scroller, under the button that opens it full screen.
final class TableBlockView: HostedBlockView {
    let scrollView = CodeBlockScrollView()
    let grid: TableGridView
    let openButton = TableOpenButton(type: .system)
    private let content: TableContent

    init(content: TableContent) {
        self.content = content
        grid = TableGridView(content: content)
        super.init(frame: .zero)
        clipsToBounds = true
        scrollView.addSubview(grid)
        addSubview(scrollView)
        openButton.setImage(
            UIImage(
                systemName: "arrow.up.left.and.arrow.down.right",
                withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote)
            ),
            for: .normal
        )
        openButton.tintColor = DocumentTextDrawing.uiColor(content.theme.secondaryText)
        openButton.accessibilityLabel = "Open Table Full Screen"
        openButton.addAction(UIAction { [weak self] _ in self?.open() }, for: .primaryActionTriggered)
        addSubview(openButton)
        grid.selectionActions = { [weak self] in self?.enclosingDocument?.selectionActions ?? [] }
    }

    required init?(coder: NSCoder) {
        nil
    }

    private func open() {
        enclosingDocument?.onOpenTable?(content.table)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        enclosingDocument?.followScrolling(self)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        let control = ViewerLayout.tableControlHeight
        let geometry = content.geometry(width: bounds.width)
        // At the table's corner, also when the table is narrower than the page.
        let corner = min(max(geometry.size.width, ViewerLayout.minimumTouchSize), bounds.width)
        openButton.frame = CGRect(
            x: corner - ViewerLayout.minimumTouchSize, y: 0, width: ViewerLayout.minimumTouchSize, height: control
        )
        scrollView.frame = CGRect(x: 0, y: control, width: bounds.width, height: max(bounds.height - control, 0))
        scrollView.contentSize = geometry.size
        grid.frame = CGRect(origin: .zero, size: geometry.size)
        grid.geometry = geometry
        showVisibleRows()
    }

    /// Called for every scroll of the document. Rows far from the screen have no views.
    func showVisibleRows() {
        guard let document = enclosingDocument else {
            grid.show(rows: grid.bounds)
            return
        }
        grid.show(rows: grid.convert(document.bounds, from: document))
    }
}

/// The part of the button that takes a touch reaches into the header row, so it is as tall as a finger needs.
final class TableOpenButton: UIButton {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let extra = max(ViewerLayout.minimumTouchSize - bounds.height, 0)
        return bounds.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: -extra, right: 0)).contains(point)
    }
}
