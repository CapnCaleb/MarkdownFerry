import Testing
import UIKit
import FerryKit
@testable import MarkdownFerry

@Test
@MainActor
func aLongCodeLineStaysOneUnwrappedLine() throws {
    let line = String(repeating: "token ", count: 40)
    let markdown = "```swift\n\(line)\n```"
    let rendered = RenderedMarkdown(markdown: markdown, theme: .standard)
    let drawn = DocumentTextDrawing.attributedString(from: rendered, theme: .standard)
    let attachment = try codeAttachment(in: drawn)

    let columnWidth: CGFloat = 180
    #expect(attachment.lineCount == 1)
    #expect(attachment.longestLineWidth > columnWidth)
    #expect(attachment.contents == Data([0]))
    #expect(attachment.fileType == CodeBlockAttachment.fileType)
    #expect(attachment.usesTextAttachmentView)

    let bounds = attachment.attachmentBounds(
        for: nil,
        proposedLineFragment: CGRect(x: 0, y: 0, width: columnWidth, height: 20),
        glyphPosition: .zero,
        characterIndex: 0
    )
    #expect(bounds.width == columnWidth)
    #expect(bounds.height == attachment.blockHeight)

    let paragraph = attachment.laidOutText.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
    #expect(paragraph?.lineBreakMode == .byClipping)

    let container = CodeBlockContainerView(attachment: attachment)
    hostForLayout(container, size: CGSize(width: columnWidth, height: attachment.blockHeight))

    let lines = textLines(in: container.textView)
    #expect(lines.count == 1)
    let lineWidth = try #require(lines.first)
    #expect(lineWidth > columnWidth)
    #expect(container.scrollView.contentSize.width > container.scrollView.bounds.width)
}

@Test
@MainActor
func copyingACodeBlockIncludesItsSource() throws {
    let markdown = "Before\n\n```swift\nlet value = 1\n```\n\nAfter"
    let rendered = RenderedMarkdown(markdown: markdown, theme: .standard)
    let drawn = DocumentTextDrawing.attributedString(from: rendered, theme: .standard)
    let copied = DocumentTextDrawing.copyingText(from: drawn, range: NSRange(location: 0, length: drawn.length))
    #expect(copied.contains("Before"))
    #expect(copied.contains("let value = 1"))
    #expect(copied.contains("After"))
    #expect(!copied.contains("\u{FFFC}"))
}

private func codeAttachment(in drawn: NSAttributedString) throws -> CodeBlockAttachment {
    var found: CodeBlockAttachment?
    drawn.enumerateAttribute(.attachment, in: NSRange(location: 0, length: drawn.length)) { value, _, stop in
        guard let attachment = value as? CodeBlockAttachment else { return }
        found = attachment
        stop.pointee = true
    }
    return try #require(found)
}

@MainActor
private func hostForLayout(_ view: UIView, size: CGSize) {
    let frame = CGRect(origin: .zero, size: size)
    if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
        let window = UIWindow(windowScene: scene)
        window.frame = frame
        window.addSubview(view)
        view.frame = frame
        window.layoutIfNeeded()
        return
    }
    view.frame = frame
    view.layoutIfNeeded()
}

@MainActor
private func textLines(in textView: UITextView) -> [CGFloat] {
    guard let manager = textView.textLayoutManager,
          let start = manager.textContentManager?.documentRange.location else {
        return []
    }
    var widths: [CGFloat] = []
    manager.enumerateTextLayoutFragments(from: start, options: [.ensuresLayout]) { fragment in
        for line in fragment.textLineFragments where line.characterRange.length > 0 {
            widths.append(line.typographicBounds.width)
        }
        return true
    }
    return widths
}
