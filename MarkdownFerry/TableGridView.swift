import FerryKit
import UIKit

/// The cells of a table, with its rules. In the document it is in a sideways scroller, and full screen in a zooming one.
///
/// Each cell is a text view, so its text can be selected, clipped, and its links opened. Only the rows near the
/// screen have views, and those are reused.
final class TableGridView: UIView {
    let content: TableContent
    var selectionActions: () -> [SelectionMenuAction] = { [] }
    var geometry = TableGeometry(columnWidths: [], rowHeights: []) {
        didSet {
            guard geometry != oldValue else { return }
            for (row, view) in rows { place(view, at: row) }
            for element in elements ?? [] { place(element) }
        }
    }
    /// Pixels for each point of text. Full screen raises it with the zoom, so the text stays sharp.
    var textScale: CGFloat? {
        didSet {
            guard textScale != oldValue else { return }
            for view in rows.values { view.setTextScale(textScale) }
        }
    }
    private(set) var rows: [Int: TableRowView] = [:]
    private var spare: [TableRowView] = []
    private var elements: [TableCellElement]?

    init(content: TableContent) {
        self.content = content
        super.init(frame: .zero)
        layer.borderWidth = ViewerLayout.tableRuleWidth
        updateBorder()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: TableGridView, _) in
            view.updateBorder()
        }
        accessibilityContainerType = .dataTable
    }

    required init?(coder: NSCoder) {
        nil
    }

    private func updateBorder() {
        layer.borderColor = DocumentTextDrawing.uiColor(content.theme.tableRule).resolvedColor(with: traitCollection).cgColor
    }

    /// Makes the rows that touch `visible`, and half as much again above and below it, and takes back the others.
    func show(rows visible: CGRect) {
        guard !geometry.rowHeights.isEmpty else { return }
        let margin = visible.height / 2
        let wanted = geometry.rows(from: visible.minY - margin, to: visible.maxY + margin)
        // A row with the selection stays, so scrolling away and back does not lose it.
        for (row, view) in rows where !wanted.contains(row) && !view.isSelecting {
            view.isHidden = true
            rows[row] = nil
            spare.append(view)
        }
        for row in wanted where rows[row] == nil {
            let view = spare.popLast() ?? TableRowView(columns: content.table.columns.count, theme: content.theme, grid: self)
            if view.superview == nil { addSubview(view) }
            view.isHidden = false
            view.show(content.cells[row], isHeader: row == 0, isLast: row == content.cells.count - 1)
            view.setTextScale(textScale)
            rows[row] = view
            place(view, at: row)
        }
    }

    private func place(_ view: TableRowView, at row: Int) {
        view.frame = geometry.rowFrame(row)
        view.layOut(columns: geometry.columnWidths)
    }
}

/// One row: its background, the rules after it and between its cells, and the cells.
final class TableRowView: UIView {
    let cells: [TableCellTextView]
    private let columnRules: [UIView]
    private let bottomRule = UIView()
    private let headerColor: UIColor

    init(columns: Int, theme: DocumentTheme, grid: TableGridView) {
        headerColor = DocumentTextDrawing.uiColor(theme.codeBackground)
        cells = (0..<columns).map { _ in TableCellTextView(theme: theme) }
        columnRules = (1..<max(columns, 1)).map { _ in UIView() }
        super.init(frame: .zero)
        for cell in cells {
            cell.delegate = grid
            cell.textDragDelegate = grid
            cell.textDragInteraction?.isEnabled = false
            addSubview(cell)
        }
        for rule in columnRules + [bottomRule] {
            rule.backgroundColor = DocumentTextDrawing.uiColor(theme.tableRule)
            rule.isUserInteractionEnabled = false
            addSubview(rule)
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    var isSelecting: Bool { cells.contains(where: \.isFirstResponder) }

    func show(_ texts: [NSAttributedString], isHeader: Bool, isLast: Bool) {
        backgroundColor = isHeader ? headerColor : .clear
        bottomRule.isHidden = isLast
        for (cell, text) in zip(cells, texts) {
            cell.attributedText = text
        }
    }

    func layOut(columns widths: [CGFloat]) {
        let padding = ViewerLayout.tableCellPadding
        let rule = ViewerLayout.tableRuleWidth
        var x: CGFloat = 0
        for (index, width) in widths.enumerated() where index < cells.count {
            cells[index].frame = CGRect(x: x, y: 0, width: width, height: bounds.height)
                .insetBy(dx: padding.width, dy: padding.height)
            x += width
            if index < columnRules.count {
                columnRules[index].frame = CGRect(x: x - rule / 2, y: 0, width: rule, height: bounds.height)
            }
        }
        bottomRule.frame = CGRect(x: 0, y: bounds.height - rule, width: bounds.width, height: rule)
    }

    func setTextScale(_ scale: CGFloat?) {
        for cell in cells {
            cell.setTextScale(scale ?? traitCollection.displayScale)
        }
    }
}

/// The text of one cell. It wraps in its column and does not scroll.
final class TableCellTextView: UITextView {
    init(theme: DocumentTheme) {
        super.init(frame: .zero, textContainer: nil)
        configureForHostedBlock()
        textContainer.lineBreakMode = .byWordWrapping
        linkTextAttributes = DocumentTextDrawing.linkAttributes(theme)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        SelectionMenu.allows(action) && super.canPerformAction(action, withSender: sender)
    }

    func setTextScale(_ scale: CGFloat) {
        func apply(to view: UIView) {
            if view.contentScaleFactor != scale { view.contentScaleFactor = scale }
            view.subviews.forEach(apply)
        }
        apply(to: self)
    }
}

extension TableGridView: UITextViewDelegate, UITextDragDelegate {
    func textView(
        _ textView: UITextView,
        editMenuForTextInRanges ranges: [NSValue],
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        let text = textView.attributedText ?? NSAttributedString()
        return SelectionMenu.menu(
            in: textView,
            quotes: ranges.flatMap { DocumentTextDrawing.quotes(from: text, range: $0.rangeValue) },
            suggested: suggestedActions,
            actions: selectionActions()
        )
    }

    func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
        DocumentTextDrawing.webLinkAction(for: textItem, defaultAction: defaultAction)
    }

    func textDraggableView(
        _ textDraggableView: UIView & UITextDraggable,
        itemsForDrag dragRequest: UITextDragRequest
    ) -> [UIDragItem] {
        []
    }
}

// MARK: - VoiceOver

/// VoiceOver gets one element for each cell, also for rows that have no views, and reads the headers from the table.
extension TableGridView: UIAccessibilityContainerDataTable {
    override var accessibilityElements: [Any]? {
        get { cellElements }
        set {}
    }

    private var cellElements: [TableCellElement] {
        if let elements { return elements }
        let made = content.cells.indices.flatMap { row in
            content.table.columns.indices.map { TableCellElement(row: row, column: $0, grid: self) }
        }
        made.forEach(place)
        elements = made
        return made
    }

    fileprivate func place(_ element: TableCellElement) {
        element.accessibilityFrameInContainerSpace = geometry.cellFrame(row: element.row, column: element.column)
    }

    func accessibilityRowCount() -> Int { content.cells.count }

    func accessibilityColumnCount() -> Int { content.table.columns.count }

    func accessibilityDataTableCellElement(forRow row: Int, column: Int) -> (any UIAccessibilityContainerDataTableCell)? {
        let columns = content.table.columns.count
        guard content.cells.indices.contains(row), (0..<columns).contains(column) else { return nil }
        return cellElements[row * columns + column]
    }

    func accessibilityHeaderElements(forColumn column: Int) -> [any UIAccessibilityContainerDataTableCell]? {
        accessibilityDataTableCellElement(forRow: 0, column: column).map { [$0] }
    }

    /// The first column names the row. Markdown has no other row header.
    func accessibilityHeaderElements(forRow row: Int) -> [any UIAccessibilityContainerDataTableCell]? {
        guard row > 0 else { return nil }
        return accessibilityDataTableCellElement(forRow: row, column: 0).map { [$0] }
    }
}

final class TableCellElement: UIAccessibilityElement, UIAccessibilityContainerDataTableCell {
    let row: Int
    let column: Int
    private weak var grid: TableGridView?
    private let links: [URL]

    init(row: Int, column: Int, grid: TableGridView) {
        self.row = row
        self.column = column
        self.grid = grid
        let text = grid.content.cells[row][column]
        var links: [URL] = []
        text.enumerateAttribute(.link, in: NSRange(location: 0, length: text.length)) { value, _, _ in
            if let url = value as? URL { links.append(url) }
        }
        self.links = links
        super.init(accessibilityContainer: grid)
        accessibilityLabel = text.length > 0 ? text.string : "Empty"
        accessibilityTraits = row == 0 ? .header : links.isEmpty ? .staticText : .link
        accessibilityCustomActions = grid.selectionActions().map { action in
            UIAccessibilityCustomAction(name: action.title, image: UIImage(systemName: action.systemImage)) { _ in
                guard let quote = ReviewQuote.prose(text.string).trimmed else { return false }
                action.handler([quote])
                return true
            }
        }
    }

    func accessibilityRowRange() -> NSRange { NSRange(location: row, length: 1) }

    func accessibilityColumnRange() -> NSRange { NSRange(location: column, length: 1) }

    override func accessibilityActivate() -> Bool {
        guard let url = links.first else { return false }
        UIApplication.shared.open(url)
        return true
    }

    /// Brings the cell into view in the scroller around the table, and in the document around that.
    override func accessibilityElementDidBecomeFocused() {
        guard let grid else { return }
        let frame = grid.geometry.cellFrame(row: row, column: column)
        var view = grid.superview
        while let current = view {
            if let scroller = current as? UIScrollView {
                scroller.scrollRectToVisible(grid.convert(frame, to: scroller), animated: false)
            }
            view = current.superview
        }
    }
}
