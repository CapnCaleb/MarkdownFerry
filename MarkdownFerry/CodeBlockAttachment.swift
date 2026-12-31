import UIKit
import FerryKit

/// A block of the document drawn by a view the text view hosts: code, a diagram, or a table.
///
/// The attachment file is a single placeholder byte. The source stays on this object, in memory.
class HostedBlockAttachment: NSTextAttachment {
    /// TextKit drops an undeclared identifier, and then it will not host the view.
    /// `public.data` is a system type. The contents are still one placeholder byte, not the source.
    static let fileType = "public.data"

    /// What a clip of the document quotes in place of the block.
    let source: String
    /// The fence tag that goes with the source.
    let language: String?
    var quote: ReviewQuote { .code(source, language: language) }

    private static let registerViewProvider: Void = {
        NSTextAttachment.registerViewProviderClass(HostedBlockViewProvider.self, forFileType: fileType)
    }()

    init(source: String, language: String?) {
        _ = Self.registerViewProvider
        self.source = source
        self.language = language
        super.init(data: nil, ofType: nil)
        allowsTextAttachmentView = true
        lineLayoutPadding = 0
        // Set after init. The designated initializer can leave these empty, and the
        // view provider is used only when both the file type and the contents are set.
        // The byte is a placeholder, not the document.
        contents = Data([0])
        fileType = Self.fileType
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// The provider answers for the size. Do not override `attachmentBounds(for:attributes:...)` on the
    /// attachment: TextKit 2 then reserves the space, treats the attachment as an image, and never loads the view.
    override func viewProvider(
        for parentView: UIView?,
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> NSTextAttachmentViewProvider? {
        let provider = HostedBlockViewProvider(
            textAttachment: self,
            parentView: parentView,
            textLayoutManager: textContainer?.textLayoutManager,
            location: location
        )
        provider.tracksTextAttachmentViewBounds = true
        return provider
    }

    /// The block's size and its place on the baseline, for the line width the document offers.
    func layoutBounds(proposedWidth: CGFloat) -> CGRect {
        .zero
    }

    func makeView() -> UIView {
        UIView()
    }
}

/// Marks a view that handles its own touches. The document's selection gestures leave it alone.
class HostedBlockView: UIView {
    /// The document this block is in. Nil until it is on screen.
    var enclosingDocument: FerryTextView? {
        var view = superview
        while let current = view {
            if let document = current as? FerryTextView { return document }
            view = current.superview
        }
        return nil
    }
}

extension UITextView {
    /// Text inside a block: read-only, selectable, and laid out in the space it is given without scrolling.
    func configureForHostedBlock() {
        isEditable = false
        isSelectable = true
        isScrollEnabled = false
        backgroundColor = .clear
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        adjustsFontForContentSizeCategory = false
        dataDetectorTypes = []
        spellCheckingType = .no
        autocorrectionType = .no
        autocapitalizationType = .none
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        alwaysBounceVertical = false
        alwaysBounceHorizontal = false
        bounces = false
    }
}

/// Hosts the block's view and sizes it. TextKit asks for the bounds here because
/// `tracksTextAttachmentViewBounds` is on. The answer is arithmetic, so it does not load the view.
final class HostedBlockViewProvider: NSTextAttachmentViewProvider {
    override func attachmentBounds(
        for attributes: [NSAttributedString.Key: Any],
        location: any NSTextLocation,
        textContainer: NSTextContainer?,
        proposedLineFragment: CGRect,
        position: CGPoint
    ) -> CGRect {
        guard let block = textAttachment as? HostedBlockAttachment else { return .zero }
        return block.layoutBounds(proposedWidth: proposedLineFragment.width - position.x)
    }

    override func loadView() {
        guard let block = textAttachment as? HostedBlockAttachment else {
            view = UIView()
            return
        }
        view = block.makeView()
    }
}

/// One fenced or indented code block.
final class CodeBlockAttachment: HostedBlockAttachment {
    let caption: String?
    let codeFont: UIFont
    let captionFont: UIFont
    let lineCount: Int
    let longestLineWidth: CGFloat
    let blockHeight: CGFloat
    /// Highlighted once, when the attachment is created. Scrolling does not tokenize again.
    let laidOutText: NSAttributedString
    fileprivate let codeBackground: UIColor
    fileprivate let captionColor: UIColor

    init(block: RenderedCodeBlock, theme: DocumentTheme, role: DocumentTextStyle) {
        let caption = block.caption.flatMap { $0.isEmpty ? nil : $0 }
        self.caption = caption
        let codeFont = DocumentTextDrawing.monospacedFont(role: role)
        let captionFont = UIFont.preferredFont(forTextStyle: .caption1)
        self.codeFont = codeFont
        self.captionFont = captionFont
        lineCount = Self.lineCount(in: block.source)
        longestLineWidth = Self.widestLine(in: block.source, font: codeFont)
        blockHeight = Self.height(
            lineCount: lineCount,
            codeFont: codeFont,
            captionFont: captionFont,
            showsCaption: caption != nil
        )
        laidOutText = Self.highlighted(block, theme: theme, font: codeFont)
        codeBackground = DocumentTextDrawing.uiColor(theme.codeBackground)
        captionColor = DocumentTextDrawing.uiColor(theme.codeSyntax.color(for: .comment))
        super.init(source: block.source, language: block.fenceTag)
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// Width is the line the document offered. The origin sits on the font baseline.
    override func layoutBounds(proposedWidth: CGFloat) -> CGRect {
        let width = proposedWidth > 0 ? proposedWidth : 1
        return CGRect(x: 0, y: codeFont.descender, width: width, height: blockHeight)
    }

    override func makeView() -> UIView {
        CodeBlockContainerView(attachment: self)
    }

    private static func lineCount(in source: String) -> Int {
        if source.isEmpty { return 1 }
        var count = 1
        for unit in source.utf16 where unit == 0x0A {
            count += 1
        }
        return count
    }

    private static func widestLine(in source: String, font: UIFont) -> CGFloat {
        let text = source as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        var widest: CGFloat = 0
        var location = 0
        while location <= text.length {
            let rest = NSRange(location: location, length: text.length - location)
            let newline = text.range(of: "\n", options: [], range: rest)
            let end = newline.location == NSNotFound ? text.length : newline.location
            let line = NSRange(location: location, length: end - location)
            let width = ceil(text.substring(with: line).size(withAttributes: attributes).width)
            widest = max(widest, width)
            if newline.location == NSNotFound { break }
            location = newline.location + newline.length
        }
        return widest
    }

    /// Dynamic Type fonts carry leading that TextKit adds to every line and `lineHeight` leaves out.
    /// Without it a long block loses its last lines.
    private static func lineHeight(of font: UIFont) -> CGFloat {
        font.lineHeight + max(font.leading, 0)
    }

    private static func height(
        lineCount: Int,
        codeFont: UIFont,
        captionFont: UIFont,
        showsCaption: Bool
    ) -> CGFloat {
        var height = ViewerLayout.codeBlockInset * 2
        height += lineHeight(of: codeFont) * CGFloat(max(lineCount, 1))
        if showsCaption {
            height += captionFont.lineHeight + ViewerLayout.captionSpacing
        }
        return ceil(height)
    }

    private static func highlighted(_ block: RenderedCodeBlock, theme: DocumentTheme, font: UIFont) -> NSAttributedString {
        let text = block.source as NSString
        let result = NSMutableAttributedString(string: block.source)
        let full = NSRange(location: 0, length: text.length)
        guard full.length > 0 else { return result }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byClipping
        let plain = DocumentTextDrawing.uiColor(theme.codeSyntax.color(for: .plain))
        result.addAttributes(
            [
                .font: font,
                .foregroundColor: plain,
                .paragraphStyle: paragraph,
            ],
            range: full
        )
        for token in block.tokens where token.utf16Length > 0 {
            let range = NSRange(location: token.utf16Location, length: token.utf16Length)
            guard range.location >= 0, NSMaxRange(range) <= text.length else { continue }
            result.addAttribute(
                .foregroundColor,
                value: DocumentTextDrawing.uiColor(theme.codeSyntax.color(for: token.kind)),
                range: range
            )
        }
        return result
    }
}

/// Caption plus a horizontal scroller. The code text view itself does not scroll, so a vertical drag can reach the document.
final class CodeBlockContainerView: HostedBlockView, UITextViewDelegate, UITextDragDelegate {
    let scrollView: CodeBlockScrollView
    let textView: CodeBlockTextView
    private let language: String?
    private let captionLabel: UILabel?

    init(attachment: CodeBlockAttachment) {
        let scrollView = CodeBlockScrollView()
        let textView = CodeBlockTextView(text: attachment.laidOutText, longestLineWidth: attachment.longestLineWidth)
        self.scrollView = scrollView
        self.textView = textView
        language = attachment.language
        if let caption = attachment.caption {
            let label = UILabel()
            label.text = caption
            label.font = attachment.captionFont
            label.textColor = attachment.captionColor
            label.numberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            label.backgroundColor = .clear
            captionLabel = label
        } else {
            captionLabel = nil
        }
        super.init(frame: .zero)
        backgroundColor = attachment.codeBackground
        clipsToBounds = true
        if let captionLabel {
            addSubview(captionLabel)
        }
        scrollView.addSubview(textView)
        addSubview(scrollView)
        textView.delegate = self
        textView.textDragDelegate = self
        textView.textDragInteraction?.isEnabled = false
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = ViewerLayout.codeBlockInset
        var cursorY = inset
        let innerWidth = max(bounds.width - inset * 2, 0)
        if let captionLabel {
            let captionHeight = captionLabel.font.lineHeight
            captionLabel.frame = CGRect(x: inset, y: cursorY, width: innerWidth, height: captionHeight)
            cursorY += captionHeight + ViewerLayout.captionSpacing
        }
        let textHeight = max(bounds.height - cursorY - inset, 0)
        scrollView.frame = CGRect(x: inset, y: cursorY, width: innerWidth, height: textHeight)
        let contentWidth = max(ceil(textView.longestLineWidth), innerWidth)
        textView.frame = CGRect(x: 0, y: 0, width: contentWidth, height: textHeight)
        scrollView.contentSize = CGSize(width: contentWidth, height: textHeight)
    }

    func textView(
        _ textView: UITextView,
        editMenuForTextInRanges ranges: [NSValue],
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        let text = (textView.text ?? "") as NSString
        return SelectionMenu.menu(
            in: textView,
            quotes: ranges.map(\.rangeValue)
                .filter { $0.location != NSNotFound && NSMaxRange($0) <= text.length }
                .compactMap { ReviewQuote.code(text.substring(with: $0), language: language).trimmed },
            suggested: suggestedActions,
            actions: enclosingDocument?.selectionActions ?? []
        )
    }

    func textDraggableView(
        _ textDraggableView: UIView & UITextDraggable,
        itemsForDrag dragRequest: UITextDragRequest
    ) -> [UIDragItem] {
        []
    }
}

/// Scrolls sideways only. A vertical drag does not begin, so the document keeps it.
final class CodeBlockScrollView: UIScrollView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        alwaysBounceHorizontal = false
        alwaysBounceVertical = false
        showsHorizontalScrollIndicator = true
        showsVerticalScrollIndicator = false
        isDirectionalLockEnabled = true
        contentInsetAdjustmentBehavior = .never
        clipsToBounds = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var contentOffset: CGPoint {
        get { super.contentOffset }
        set { super.contentOffset = CGPoint(x: newValue.x, y: 0) }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === panGestureRecognizer else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        guard contentSize.width > bounds.width + 1 else { return false }
        let velocity = panGestureRecognizer.velocity(in: self)
        guard abs(velocity.x) > abs(velocity.y) else { return false }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
}

/// Non-scrolling code text.
final class CodeBlockTextView: UITextView {
    let longestLineWidth: CGFloat

    init(text: NSAttributedString, longestLineWidth: CGFloat) {
        self.longestLineWidth = longestLineWidth
        super.init(frame: .zero, textContainer: nil)
        attributedText = text
        configureForHostedBlock()
        textContainer.widthTracksTextView = false
        textContainer.lineBreakMode = .byClipping
        textContainer.size = CGSize(width: max(longestLineWidth, 1), height: CGFloat.greatestFiniteMagnitude)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        textContainer.widthTracksTextView = false
        textContainer.lineBreakMode = .byClipping
        let width = max(bounds.width, longestLineWidth, 1)
        textContainer.size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        super.layoutSubviews()
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        SelectionMenu.allows(action) && super.canPerformAction(action, withSender: sender)
    }
}
