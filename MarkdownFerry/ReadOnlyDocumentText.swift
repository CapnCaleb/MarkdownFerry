import FerryKit
import SwiftUI
import UIKit

/// A future selection-menu item. The list is empty until a later step adds one, such as clip to agent.
nonisolated struct SelectionMenuAction: Identifiable, Sendable {
    let id: String
    let title: String
    let systemImage: String
    private let handler: @Sendable (String) -> Void

    init(title: String, systemImage: String, handler: @escaping @Sendable (String) -> Void) {
        self.id = title
        self.title = title
        self.systemImage = systemImage
        self.handler = handler
    }

    func perform(_ selectedText: String) {
        handler(selectedText)
    }
}

/// Chooses the edit menu for the current selection.
///
/// An empty selection keeps the system menu. A selection keeps the suggested actions, except Share,
/// and then any extra actions. Copy stays. Share would present a share sheet.
enum SelectionMenu {
    static func actions(from actions: [SelectionMenuAction], selectedText: String) -> [SelectionMenuAction] {
        guard !selectedText.isEmpty else { return [] }
        return actions
    }

    static func menuElements(
        suggested: [UIMenuElement],
        extras: [SelectionMenuAction],
        selectedText: String
    ) -> [UIMenuElement] {
        let kept = suggested.compactMap { withoutExport($0) }
        let added = actions(from: extras, selectedText: selectedText).map { action in
            UIAction(title: action.title, image: UIImage(systemName: action.systemImage)) { _ in
                action.perform(selectedText)
            }
        }
        return kept + added
    }

    static func withoutExport(_ element: UIMenuElement) -> UIMenuElement? {
        if isShare(element) { return nil }
        guard let menu = element as? UIMenu else { return element }
        let children = menu.children.compactMap { withoutExport($0) }
        if children.count == menu.children.count { return menu }
        return menu.replacingChildren(children)
    }

    static func isShare(_ element: UIMenuElement) -> Bool {
        if let menu = element as? UIMenu, menu.identifier == .share {
            return true
        }
        if let action = element as? UIAction, action.identifier.rawValue == UIMenu.Identifier.share.rawValue {
            return true
        }
        return false
    }
}

/// A read-only TextKit 2 text view. UIKit is here because SwiftUI cannot add a selection-menu action.
struct ReadOnlyDocumentText: UIViewRepresentable {
    var markdown: String
    var rendered: RenderedMarkdown
    var theme: DocumentTheme
    var chrome: ReadingChrome
    var dynamicTypeSize: DynamicTypeSize
    var jumpAnchor: HeadingAnchor?
    var jumpGeneration: Int
    var selectionActions: [SelectionMenuAction]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> FerryTextView {
        let view = FerryTextView()
        view.isEditable = false
        view.isSelectable = true
        view.adjustsFontForContentSizeCategory = false
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(
            top: ViewerLayout.padding,
            left: ViewerLayout.padding,
            bottom: ViewerLayout.padding,
            right: ViewerLayout.padding
        )
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.widthTracksTextView = true
        view.dataDetectorTypes = []
        view.spellCheckingType = .no
        view.autocorrectionType = .no
        view.alwaysBounceVertical = true
        view.contentInsetAdjustmentBehavior = .automatic
        view.topEdgeEffect.style = .automatic
        view.bottomEdgeEffect.style = .automatic
        view.topEdgeEffect.isHidden = false
        view.bottomEdgeEffect.isHidden = false
        view.delegate = context.coordinator
        view.textDragDelegate = context.coordinator
        view.textDragInteraction?.isEnabled = false
        let coordinator = context.coordinator
        view.onLayout = { [weak view, weak coordinator] in
            guard let view, let coordinator else { return }
            coordinator.applyPending(in: view)
        }
        return view
    }

    func updateUIView(_ textView: FerryTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.actions = selectionActions
        textView.textDragDelegate = coordinator
        textView.textDragInteraction?.isEnabled = false
        textView.onLayout = { [weak textView, weak coordinator] in
            guard let textView, let coordinator else { return }
            coordinator.applyPending(in: textView)
        }

        let token = Coordinator.DrawToken(
            markdown: markdown,
            theme: theme,
            chrome: chrome,
            dynamicTypeSize: dynamicTypeSize
        )
        if coordinator.token != token {
            let markdownChanged = coordinator.token?.markdown != markdown
            let captured = coordinator.token == nil ? nil : coordinator.visibleUTF16(in: textView)
            let capturedPlace = captured.flatMap { coordinator.outline.place(atUTF16: $0) }
            coordinator.prepareReplacement(
                markdownChanged: markdownChanged,
                utf16: captured,
                place: capturedPlace,
                outline: rendered.outline
            )
            coordinator.suppress = true
            textView.attributedText = DocumentTextDrawing.attributedString(from: rendered)
            textView.backgroundColor = DocumentTextDrawing.uiColor(theme.background)
            textView.linkTextAttributes = [
                .foregroundColor: DocumentTextDrawing.uiColor(theme.link),
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ]
            DocumentTextDrawing.applyChrome(chrome, theme: theme, to: textView)
            coordinator.token = token
            coordinator.suppress = false
        }

        coordinator.noteJump(generation: jumpGeneration, anchor: jumpAnchor)
        coordinator.applyPending(in: textView)
    }

    final class Coordinator: NSObject, UITextViewDelegate, UITextDragDelegate {
        var actions: [SelectionMenuAction] = []
        var outline: [MarkdownHeading] = []
        var token: DrawToken?
        var suppress = false
        private var pending: PendingScroll?
        private var applying = false
        private var jumpGeneration = 0

        func prepareReplacement(
            markdownChanged: Bool,
            utf16: Int?,
            place: ReadingPlace?,
            outline: [MarkdownHeading]
        ) {
            self.outline = outline
            if let utf16 {
                pending = markdownChanged ? .place(place) : .utf16(utf16)
            }
        }

        func noteJump(generation: Int, anchor: HeadingAnchor?) {
            guard jumpGeneration != generation else { return }
            jumpGeneration = generation
            if let anchor {
                pending = .heading(anchor)
            }
        }

        func applyPending(in textView: FerryTextView) {
            guard !suppress, !applying, let pending else { return }
            guard textView.bounds.width > 0, textView.bounds.height > 0 else { return }
            applying = true
            defer { applying = false }
            let finished: Bool
            switch pending {
            case .utf16(let offset):
                finished = scroll(to: offset, in: textView, animated: false)
            case .place(nil):
                finished = scrollToTop(in: textView)
            case .place(let place?):
                if let heading = outline.heading(for: place) {
                    finished = scroll(to: heading.utf16Location, in: textView, animated: false)
                } else {
                    finished = scrollToTop(in: textView)
                }
            case .heading(let anchor):
                guard let heading = outline.first(where: { $0.anchor == anchor }) else {
                    self.pending = nil
                    return
                }
                finished = scroll(to: heading.utf16Location, in: textView, animated: true)
            }
            if finished {
                self.pending = nil
            }
        }

        func textView(
            _ textView: UITextView,
            editMenuForTextInRanges ranges: [NSValue],
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            let selected = selectedText(in: textView, ranges: ranges)
            guard !selected.isEmpty else { return nil }
            return UIMenu(children: SelectionMenu.menuElements(
                suggested: suggestedActions,
                extras: actions,
                selectedText: selected
            ))
        }

        func textDraggableView(
            _ textDraggableView: UIView & UITextDraggable,
            itemsForDrag dragRequest: UITextDragRequest
        ) -> [UIDragItem] {
            []
        }

        func textView(
            _ textView: UITextView,
            primaryActionFor textItem: UITextItem,
            defaultAction: UIAction
        ) -> UIAction? {
            guard case .link(let url) = textItem.content else { return nil }
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                return nil
            }
            return defaultAction
        }

        func visibleUTF16(in textView: UITextView) -> Int {
            let point = CGPoint(
                x: textView.textContainerInset.left + textView.textContainer.lineFragmentPadding,
                y: textView.adjustedContentInset.top
            )
            guard let position = textView.closestPosition(to: point) else { return 0 }
            return textView.offset(from: textView.beginningOfDocument, to: position)
        }

        private func scroll(to location: Int, in textView: UITextView, animated: Bool) -> Bool {
            guard textView.contentSize.height > 0 else { return false }
            let length = (textView.text as NSString?)?.length ?? 0
            let clamped = min(max(location, 0), length)
            guard let position = textView.position(from: textView.beginningOfDocument, offset: clamped),
                  let range = textView.textRange(from: position, to: position) else {
                return false
            }
            let rect = textView.firstRect(for: range)
            guard !rect.isNull, !rect.isInfinite else { return false }
            if rect == .zero, clamped > 0 {
                return false
            }
            let contentY = textView.contentOffset.y + rect.minY
            let minimum = -textView.adjustedContentInset.top
            let maximum = max(
                minimum,
                textView.contentSize.height - textView.bounds.height + textView.adjustedContentInset.bottom
            )
            let target = min(max(contentY - textView.adjustedContentInset.top, minimum), maximum)
            suppress = true
            textView.setContentOffset(CGPoint(x: 0, y: target), animated: animated)
            suppress = false
            return true
        }

        private func scrollToTop(in textView: UITextView) -> Bool {
            guard textView.bounds.height > 0 else { return false }
            suppress = true
            textView.setContentOffset(
                CGPoint(x: 0, y: -textView.adjustedContentInset.top),
                animated: false
            )
            suppress = false
            return true
        }

        private func selectedText(in textView: UITextView, ranges: [NSValue]) -> String {
            let storage = (textView.text ?? "") as NSString
            return ranges.map { value in
                let range = value.rangeValue
                guard range.location != NSNotFound, range.location >= 0, NSMaxRange(range) <= storage.length else {
                    return ""
                }
                return storage.substring(with: range)
            }.joined()
        }
    }
}

extension ReadOnlyDocumentText.Coordinator {
    enum PendingScroll {
        case utf16(Int)
        case place(ReadingPlace?)
        case heading(HeadingAnchor)
    }

    struct DrawToken: Equatable {
        var markdown: String
        var theme: DocumentTheme
        var chrome: ReadingChrome
        var dynamicTypeSize: DynamicTypeSize
    }
}

final class FerryTextView: UITextView {
    var onLayout: (() -> Void)?
    private var deliveringLayout = false

    /// Copy stays on this device. The general pasteboard is the normal copy; it is not handed off.
    override func copy(_ sender: Any?) {
        guard let range = selectedTextRange, let selected = text(in: range), !selected.isEmpty else { return }
        UIPasteboard.general.setObjects([selected], localOnly: true, expirationDate: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !deliveringLayout else { return }
        deliveringLayout = true
        onLayout?()
        deliveringLayout = false
    }
}

enum DocumentTextDrawing {
    static func applyChrome(_ chrome: ReadingChrome, theme: DocumentTheme, to textView: UITextView) {
        switch chrome {
        case .system:
            textView.overrideUserInterfaceStyle = .unspecified
        case .light:
            textView.overrideUserInterfaceStyle = .light
        case .dark:
            textView.overrideUserInterfaceStyle = .dark
        }
        // Assigning the system tint object is the same as nil, and a dynamic color that
        // resolves to it cannot be used as a view tint.
        if case .tint = theme.selection {
            textView.tintColor = nil
        } else {
            textView.tintColor = uiColor(theme.selection)
        }
    }

    static func color(_ palette: DocumentPaletteColor) -> Color {
        Color(uiColor: uiColor(palette))
    }

    static func uiColor(_ palette: DocumentPaletteColor) -> UIColor {
        switch palette {
        case .label:
            .label
        case .secondaryLabel:
            .secondaryLabel
        case .link:
            .link
        case .systemBackground:
            .systemBackground
        case .secondarySystemBackground:
            .secondarySystemBackground
        case .separator:
            .separator
        case .tint:
            .tintColor
        case .rgba(let light, let dark):
            UIColor { traits in
                let channel = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: channel.red, green: channel.green, blue: channel.blue, alpha: channel.alpha)
            }
        }
    }

    static func attributedString(from rendered: RenderedMarkdown) -> NSAttributedString {
        let result = NSMutableAttributedString()
        var styles: [ParagraphKey: NSParagraphStyle] = [:]
        for run in rendered.content.runs {
            let text = String(rendered.content[run.range].characters)
            guard !text.isEmpty else { continue }
            let presentation = run[MarkdownPresentationAttribute.self]
            let key = ParagraphKey(
                quoteDepth: presentation?.quoteDepth ?? 0,
                listDepth: presentation?.listDepth ?? 0,
                wrapsCharacters: presentation?.wrapsCharacters ?? false
            )
            let style = styles[key] ?? paragraphStyle(key)
            styles[key] = style
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font(presentation),
                .foregroundColor: uiColor(presentation?.color ?? .label),
                .paragraphStyle: style,
            ]
            if let background = presentation?.background {
                attributes[.backgroundColor] = uiColor(background)
            }
            if let glow = presentation?.glow {
                let shadow = NSShadow()
                shadow.shadowColor = uiColor(glow.color)
                shadow.shadowBlurRadius = CGFloat(glow.radius)
                shadow.shadowOffset = .zero
                attributes[.shadow] = shadow
            }
            if presentation?.strikethrough == true {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            if let link = run.link {
                attributes[.link] = link
            }
            result.append(NSAttributedString(string: text, attributes: attributes))
        }
        return result
    }

    private static func font(_ presentation: MarkdownPresentation?) -> UIFont {
        let style = (presentation?.role ?? .body).uiTextStyle
        var font = UIFont.preferredFont(forTextStyle: style)
        if presentation?.monospaced == true, let monospaced = font.fontDescriptor.withDesign(.monospaced) {
            font = UIFont(descriptor: monospaced, size: font.pointSize)
        }
        var traits = font.fontDescriptor.symbolicTraits
        if presentation?.strong == true {
            traits.insert(.traitBold)
        }
        if presentation?.emphasis == true {
            traits.insert(.traitItalic)
        }
        if traits != font.fontDescriptor.symbolicTraits, let described = font.fontDescriptor.withSymbolicTraits(traits) {
            font = UIFont(descriptor: described, size: font.pointSize)
        }
        return font
    }

    private static func paragraphStyle(_ key: ParagraphKey) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        let indent = ViewerLayout.padding * CGFloat(key.quoteDepth + key.listDepth)
        style.firstLineHeadIndent = indent
        style.headIndent = indent
        style.lineBreakMode = key.wrapsCharacters ? .byCharWrapping : .byWordWrapping
        return style
    }
}

private struct ParagraphKey: Hashable {
    var quoteDepth: Int
    var listDepth: Int
    var wrapsCharacters: Bool
}

extension DocumentTextStyle {
    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle:
            .largeTitle
        case .title:
            .title1
        case .title2:
            .title2
        case .title3:
            .title3
        case .headline:
            .headline
        case .subheadline:
            .subheadline
        case .body:
            .body
        case .callout:
            .callout
        case .caption:
            .caption1
        case .footnote:
            .footnote
        }
    }
}
