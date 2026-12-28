import FerryKit
import UIKit

/// One mermaid fence. It is a short placeholder, then the drawing fitted to the column, or the source when
/// the diagram could not be drawn.
final class DiagramAttachment: HostedBlockAttachment {
    enum State {
        case waiting
        case drawn(DiagramDrawing)
        case failed
    }

    var state = State.waiting
    /// What this attachment is waiting for or showing. Set for the theme and appearance on screen.
    var request: DiagramRequest?
    var onOpen: ((DiagramDrawing) -> Void)?

    let captionFont = UIFont.preferredFont(forTextStyle: .caption1)
    let captionColor: UIColor
    let canvas: UIColor
    private let descent: CGFloat
    private let fallback: CodeBlockAttachment
    private var preview: (size: CGSize, image: UIImage)?

    static let failureCaption = "Diagram could not be rendered"

    init(block: RenderedCodeBlock, theme: DocumentTheme, role: DocumentTextStyle) {
        var source = block
        source.caption = Self.failureCaption
        fallback = CodeBlockAttachment(block: source, theme: theme, role: role)
        descent = fallback.codeFont.descender
        captionColor = DocumentTextDrawing.uiColor(theme.codeSyntax.color(for: .comment))
        canvas = DocumentTextDrawing.uiColor(MermaidThemeVariables(theme: theme).canvas)
        super.init(source: block.source, language: block.fenceTag)
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// False when this is already what is on screen.
    func take(_ outcome: DiagramOutcome) -> Bool {
        switch (outcome, state) {
        case (.drawn(let new), .drawn(let shown)) where new === shown:
            return false
        case (.failed, .failed):
            return false
        case (.drawn(let new), _):
            state = .drawn(new)
        case (.failed, _):
            state = .failed
        }
        preview = nil
        return true
    }

    override func layoutBounds(proposedWidth: CGFloat) -> CGRect {
        let width = max(proposedWidth, 1)
        let content: CGFloat
        switch state {
        case .waiting:
            content = ViewerLayout.diagramPlaceholderHeight
        case .drawn(let drawing):
            content = Self.previewSize(of: drawing, width: width).height
        case .failed:
            return fallback.layoutBounds(proposedWidth: proposedWidth)
        }
        let height = ViewerLayout.codeBlockInset * 2 + captionFont.lineHeight + ViewerLayout.rowSpacing + content
        return CGRect(x: 0, y: descent, width: width, height: ceil(height))
    }

    override func makeView() -> UIView {
        if case .failed = state { return fallback.makeView() }
        return DiagramPreviewView(attachment: self)
    }

    /// Fitted to the block's width. A small diagram keeps its own size.
    static func previewSize(of drawing: DiagramDrawing, width: CGFloat) -> CGSize {
        let inner = max(width - ViewerLayout.codeBlockInset * 2, 1)
        let scale = min(1, inner / drawing.size.width)
        return CGSize(width: drawing.size.width * scale, height: drawing.size.height * scale)
    }

    func cachedPreview(size: CGSize) -> UIImage? {
        preview?.size == size ? preview?.image : nil
    }

    /// Rasterized away from the main thread, once for each width.
    func loadPreview(of drawing: DiagramDrawing, size: CGSize, scale: CGFloat) async -> UIImage {
        let image = await drawing.image(size: size, scale: scale)
        preview = (size, image)
        return image
    }
}

/// The drawing under a one-line hint. A tap opens it full screen. A drag stays with the document.
final class DiagramPreviewView: HostedBlockView {
    let imageView = UIImageView()
    private let attachment: DiagramAttachment
    private let drawing: DiagramDrawing?
    private let captionLabel = UILabel()
    private var loading: (size: CGSize, task: Task<Void, Never>)?

    init(attachment: DiagramAttachment) {
        self.attachment = attachment
        if case .drawn(let drawing) = attachment.state {
            self.drawing = drawing
        } else {
            drawing = nil
        }
        super.init(frame: .zero)
        backgroundColor = attachment.canvas
        clipsToBounds = true
        captionLabel.text = drawing == nil ? "Drawing diagram" : "Tap to zoom"
        captionLabel.font = attachment.captionFont
        captionLabel.textColor = attachment.captionColor
        addSubview(captionLabel)
        addSubview(imageView)

        isAccessibilityElement = true
        accessibilityLabel = drawing == nil ? "Drawing diagram" : "Diagram"
        if drawing != nil {
            accessibilityTraits = [.image, .button]
            accessibilityHint = "Opens the diagram full screen"
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(open)))
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    isolated deinit {
        loading?.task.cancel()
    }

    @objc private func open() {
        guard let drawing else { return }
        attachment.onOpen?(drawing)
    }

    override func accessibilityActivate() -> Bool {
        guard drawing != nil else { return false }
        open()
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = ViewerLayout.codeBlockInset
        let captionHeight = attachment.captionFont.lineHeight
        captionLabel.frame = CGRect(x: inset, y: inset, width: max(bounds.width - inset * 2, 0), height: captionHeight)
        guard let drawing, bounds.width > 0 else { return }
        let size = DiagramAttachment.previewSize(of: drawing, width: bounds.width)
        imageView.frame = CGRect(
            x: (bounds.width - size.width) / 2,
            y: inset + captionHeight + ViewerLayout.rowSpacing,
            width: size.width,
            height: size.height
        )
        showPreview(of: drawing, size: size)
    }

    private func showPreview(of drawing: DiagramDrawing, size: CGSize) {
        if let image = attachment.cachedPreview(size: size) {
            imageView.image = image
            return
        }
        guard loading?.size != size else { return }
        loading?.task.cancel()
        let scale = traitCollection.displayScale
        loading = (size, Task { [weak self, attachment] in
            let image = await attachment.loadPreview(of: drawing, size: size, scale: scale)
            guard !Task.isCancelled else { return }
            self?.imageView.image = image
        })
    }
}
