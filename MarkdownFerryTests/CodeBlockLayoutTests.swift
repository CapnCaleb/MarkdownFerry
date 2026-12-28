import SwiftUI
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

    let bounds = attachment.layoutBounds(proposedWidth: columnWidth)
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

/// The reader once kept the space for a code block and never loaded its view, so the page was blank there.
@Test
@MainActor
func aCodeBlockIsHostedInTheReaderWithTextBelowIt() throws {
    let code = (1...12).map { "let value\($0) = \"\(String(repeating: "wide ", count: 20))\"" }.joined(separator: "\n")
    let markdown = "# Before\n\n```swift\n\(code)\n```\n\n## After\n\nThe text after the block."
    let reader = try hostedReader(markdown: markdown, theme: ReadingTheme.gridglow.documentTheme)
    let textView = reader.textView

    let container = try #require(firstSubview(of: CodeBlockContainerView.self, in: textView))
    let frame = container.convert(container.bounds, to: textView)
    let columnWidth = textView.bounds.width - ViewerLayout.padding * 2
    let attachment = try codeAttachment(in: textView.attributedText)
    #expect(abs(frame.width - columnWidth) <= 1)
    #expect(abs(frame.height - attachment.blockHeight) <= 1)
    #expect(frame.height < textView.bounds.height)
    #expect(container.textView.text == code)

    let blockFragment = try fragmentFrame(of: "\u{FFFC}", in: textView)
    let afterFragment = try fragmentFrame(of: "After", in: textView)
    #expect(blockFragment.height.isFinite && blockFragment.height >= attachment.blockHeight)
    #expect(afterFragment.minY >= blockFragment.maxY)
    #expect(afterFragment.maxY < textView.bounds.height)
}

@Test(arguments: [DocumentTextStyle.body, .callout, .footnote, .caption, .title2, .largeTitle])
@MainActor
func aCodeBlockIsTallEnoughForItsLastLine(style: DocumentTextStyle) throws {
    let code = (1...60).map { "line(\($0)) // 日本語 🚢" }.joined(separator: "\n")
    let block = RenderedCodeBlock(source: code, language: nil, caption: "Swift", tokens: [])
    let attachment = CodeBlockAttachment(block: block, theme: .standard, role: style)
    let container = CodeBlockContainerView(attachment: attachment)
    hostForLayout(container, size: CGSize(width: 408, height: attachment.blockHeight))
    #expect(textLines(in: container.textView).count == 60)
    let manager = try #require(container.textView.textLayoutManager)
    #expect(manager.usageBoundsForTextContainer.height <= container.scrollView.bounds.height + 1)
}

@Test
@MainActor
func aHeadingBelowTallCodeBlocksScrollsToTheTop() throws {
    let block = "```swift\n" + Array(repeating: "let value = 1", count: 50).joined(separator: "\n") + "\n```"
    let filler = Array(repeating: "Filler paragraph.", count: 80).joined(separator: "\n\n")
    let markdown = "# Top\n\n\(block)\n\n\(block)\n\n\(block)\n\n## Target\n\n\(filler)"
    let reader = try hostedReader(markdown: markdown, theme: .standard)
    let textView = reader.textView
    let anchor = try #require(reader.rendered.outline.first { $0.title == "Target" }?.anchor)
    reader.coordinator.noteJump(generation: 1, anchor: anchor)
    reader.coordinator.applyPending(in: textView)
    textView.layoutIfNeeded()

    let top = textView.contentOffset.y + textView.adjustedContentInset.top
    let heading = try fragmentFrame(of: "Target", in: textView).minY + textView.textContainerInset.top
    #expect(heading > 3000)
    #expect(abs(heading - top) <= 1)
}

@MainActor
private struct HostedReader {
    var window: UIWindow
    var textView: FerryTextView
    var coordinator: ReadOnlyDocumentText.Coordinator
    var rendered: RenderedMarkdown
}

/// The reader itself, in a window the size of an iPhone.
@MainActor
private func hostedReader(markdown: String, theme: DocumentTheme) throws -> HostedReader {
    let rendered = RenderedMarkdown(markdown: markdown, theme: theme)
    let reader = ReadOnlyDocumentText(
        markdown: markdown,
        rendered: rendered,
        theme: theme,
        chrome: .dark,
        dynamicTypeSize: .large,
        verticalSafeArea: EdgeInsets(),
        jumpAnchor: nil,
        jumpGeneration: 0,
        selectionActions: []
    )
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 440, height: 956)
    window.rootViewController = UIHostingController(rootView: reader)
    window.isHidden = false
    window.layoutIfNeeded()
    let textView = try #require(firstSubview(of: FerryTextView.self, in: window))
    textView.layoutIfNeeded()
    let coordinator = try #require(textView.delegate as? ReadOnlyDocumentText.Coordinator)
    return HostedReader(window: window, textView: textView, coordinator: coordinator, rendered: rendered)
}

@MainActor
private func firstSubview<Found: UIView>(of type: Found.Type, in view: UIView) -> Found? {
    if let found = view as? Found { return found }
    for subview in view.subviews {
        if let found = firstSubview(of: type, in: subview) { return found }
    }
    return nil
}

/// Frame of the layout fragment holding `text`, without forcing a layout the reader did not do.
@MainActor
private func fragmentFrame(of text: String, in textView: UITextView) throws -> CGRect {
    let manager = try #require(textView.textLayoutManager)
    let content = try #require(manager.textContentManager)
    let offset = (textView.text as NSString).range(of: text).location
    try #require(offset != NSNotFound)
    let location = try #require(content.location(content.documentRange.location, offsetBy: offset))
    return try #require(manager.textLayoutFragment(for: location)).layoutFragmentFrame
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
