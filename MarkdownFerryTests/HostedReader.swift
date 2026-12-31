import FerryKit
import SwiftUI
import Testing
import UIKit
@testable import MarkdownFerry

@MainActor
struct HostedReader {
    var window: UIWindow
    var textView: FerryTextView
    var coordinator: ReadOnlyDocumentText.Coordinator
    var rendered: RenderedMarkdown
}

/// The reader itself, in a window the size of an iPhone.
@MainActor
func hostedReader(
    markdown: String,
    theme: DocumentTheme,
    diagrams: DiagramStore? = nil,
    onOpenTable: @escaping (RenderedTable) -> Void = { _ in }
) throws -> HostedReader {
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
        selectionActions: [],
        diagrams: diagrams ?? DiagramStore(),
        onOpenDiagram: { _ in },
        onOpenTable: onOpenTable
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
func firstSubview<Found: UIView>(of type: Found.Type, in view: UIView) -> Found? {
    if let found = view as? Found { return found }
    for subview in view.subviews {
        if let found = firstSubview(of: type, in: subview) { return found }
    }
    return nil
}

/// Frame of the layout fragment holding `text`, without forcing a layout the reader did not do.
@MainActor
func fragmentFrame(of text: String, in textView: UITextView) throws -> CGRect {
    let offset = (textView.text as NSString).range(of: text).location
    try #require(offset != NSNotFound)
    return try fragmentFrame(atUTF16: offset, in: textView)
}

@MainActor
func fragmentFrame(atUTF16 offset: Int, in textView: UITextView) throws -> CGRect {
    let manager = try #require(textView.textLayoutManager)
    let content = try #require(manager.textContentManager)
    let location = try #require(content.location(content.documentRange.location, offsetBy: offset))
    return try #require(manager.textLayoutFragment(for: location)).layoutFragmentFrame
}
