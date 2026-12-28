import FerryKit
import Testing
import UIKit
@testable import MarkdownFerry

private let copyCommand = UICommand(title: "Copy", action: #selector(UIResponderStandardEditActions.copy(_:)))
private let lookUp = UIAction(title: "Look Up") { _ in }
private let translate = UIAction(title: "Translate") { _ in }

@Test
@MainActor
func selectionMenuPutsClipFirstAndDropsCopyAndShare() {
    let share = UIMenu(title: "Share", identifier: .share, children: [UIAction(title: "Save to Files") { _ in }])
    let edit = UIMenu(title: "Edit", identifier: .standardEdit, children: [copyCommand, lookUp])
    let clip = SelectionMenuAction(title: "Clip", systemImage: ReviewSymbol.clip) { _ in }
    let elements = SelectionMenu.elements(
        suggested: [edit, share, translate],
        actions: [clip],
        quotes: [.prose("hello")]
    )
    #expect(elements.map(\.title) == ["Clip", "Edit", "Translate"])
    #expect((elements[1] as? UIMenu)?.children.map(\.title) == ["Look Up"])

    let nothingSelected = SelectionMenu.elements(suggested: [lookUp], actions: [clip], quotes: [])
    #expect(nothingSelected.map(\.title) == ["Look Up"])
}

@Test
@MainActor
func aSelectionAcrossACodeBlockIsProseThenCodeThenProse() throws {
    let markdown = "Before\n\n```swift\nlet value = 1\n```\n\nAfter"
    let drawn = DocumentTextDrawing.attributedString(
        from: RenderedMarkdown(markdown: markdown, theme: .standard), theme: .standard
    )
    let all = DocumentTextDrawing.quotes(from: drawn, range: NSRange(location: 0, length: drawn.length))
    #expect(all == [.prose("Before"), .code("let value = 1", language: "swift"), .prose("After")])
    #expect(DocumentTextDrawing.quotes(from: drawn, range: NSRange(location: 0, length: 3)) == [.prose("Bef")])
    #expect(DocumentTextDrawing.quotes(from: drawn, range: NSRange(location: 0, length: 0)).isEmpty)
    #expect(DocumentTextDrawing.quotes(from: drawn, range: NSRange(location: 0, length: drawn.length + 1)).isEmpty)
}

/// The document's text view and a code block's own text view both clip, and neither copies.
@Test
@MainActor
func proseAndCodeBlocksBothClipAndNeitherCopies() throws {
    let markdown = "A paragraph.\n\n```swift\nlet value = 1\nlet other = 2\n```"
    let reader = try hostedReader(markdown: markdown, theme: .standard)
    var clipped: [[ReviewQuote]] = []
    reader.textView.selectionActions = [
        SelectionMenuAction(title: "Clip", systemImage: ReviewSymbol.clip) { clipped.append($0) },
    ]

    let block = try #require(firstSubview(of: CodeBlockContainerView.self, in: reader.textView))
    let views: [(UITextView, NSRange)] = [
        (reader.textView, NSRange(location: 2, length: 9)),
        (block.textView, NSRange(location: 0, length: 13)),
    ]
    for (textView, range) in views {
        textView.becomeFirstResponder()
        textView.selectedRange = range
        #expect(!textView.canPerformAction(#selector(UIResponderStandardEditActions.copy(_:)), withSender: nil))
        let menu = try #require(textView.delegate?.textView?(
            textView,
            editMenuForTextInRanges: [NSValue(range: range)],
            suggestedActions: [UIMenu(options: .displayInline, children: [copyCommand, lookUp])]
        ))
        #expect(menu.children.first?.title == "Clip")
        #expect((menu.children.last as? UIMenu)?.children.map(\.title) == ["Look Up"])
        try #require(menu.children.first as? UIAction).performWithSender(nil, target: nil)
        #expect(textView.selectedRange.length == 0)
    }
    #expect(clipped == [[.prose("paragraph")], [.code("let value = 1", language: "swift")]])
}
