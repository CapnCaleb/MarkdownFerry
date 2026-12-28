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
    /// Safe area of the reader, including the navigation bar and a top safe-area bar.
    /// The text view draws under those bars; this inset keeps the top line below them.
    var verticalSafeArea: EdgeInsets
    var jumpAnchor: HeadingAnchor?
    var jumpGeneration: Int
    var selectionActions: [SelectionMenuAction]
    var diagrams: DiagramStore
    var onOpenDiagram: (OpenedDiagram) -> Void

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
        view.contentInsetAdjustmentBehavior = .never
        view.automaticallyAdjustsScrollIndicatorInsets = false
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
        coordinator.onOpenDiagram = onOpenDiagram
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
        // Captured before the token is stored. Assigning the token, or the attributed
        // string, would make this look like a later update and would drop the offset to zero.
        let firstDraw = coordinator.token == nil
        let wasPinned = firstDraw || coordinator.isPinned(textView)
        let redraws = coordinator.token != token
        if redraws {
            let markdownChanged = coordinator.token?.markdown != markdown
            let captured = firstDraw ? nil : coordinator.visibleUTF16(in: textView)
            let capturedPlace = captured.flatMap { coordinator.outline.place(atUTF16: $0) }
            coordinator.prepareReplacement(
                markdownChanged: markdownChanged,
                utf16: captured,
                place: capturedPlace,
                outline: rendered.outline
            )
            coordinator.suppress = true
            textView.attributedText = DocumentTextDrawing.attributedString(from: rendered, theme: theme)
            textView.backgroundColor = DocumentTextDrawing.uiColor(theme.background)
            textView.linkTextAttributes = [
                .foregroundColor: DocumentTextDrawing.uiColor(theme.link),
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ]
            DocumentTextDrawing.applyChrome(chrome, theme: theme, to: textView)
            coordinator.token = token
            coordinator.suppress = false
        }
        coordinator.showDiagrams(
            from: diagrams,
            theme: theme,
            style: context.environment.colorScheme == .dark ? .dark : .light,
            replaced: redraws,
            in: textView
        )

        coordinator.syncReading(
            topInset: verticalSafeArea.top,
            bottomInset: verticalSafeArea.bottom,
            jumpGeneration: jumpGeneration,
            jumpAnchor: jumpAnchor,
            pinToTop: wasPinned,
            in: textView
        )
    }

    final class Coordinator: NSObject, UITextViewDelegate, UITextDragDelegate {
        var actions: [SelectionMenuAction] = []
        var outline: [MarkdownHeading] = []
        var token: DrawToken?
        var suppress = false
        private var pending: PendingScroll?
        private var applying = false
        private var jumpGeneration = 0
        private var requestedTopInset: CGFloat = 0
        private var requestedBottomInset: CGFloat = 0
        /// Where a programmatic scroll should stay until the reader drags.
        /// A sheet dismissing on top of the text view can put the offset back.
        private var held: HeldPlace?
        private var heldCorrections = 0
        var onOpenDiagram: ((OpenedDiagram) -> Void)?
        private var diagramStyle: UIUserInterfaceStyle?
        private var unresolvedAttempts = 0

        func isPinned(_ textView: UITextView) -> Bool {
            abs(textView.contentOffset.y + textView.adjustedContentInset.top) <= 1
        }

        func prepareReplacement(
            markdownChanged: Bool,
            utf16: Int?,
            place: ReadingPlace?,
            outline: [MarkdownHeading]
        ) {
            self.outline = outline
            held = nil
            if let utf16 {
                pending = markdownChanged ? .place(place) : .utf16(utf16)
            }
        }

        /// Applies the safe-area insets, records a new jump, and moves the offset.
        ///
        /// `pinToTop` is the position from before this update. Assigning attributed text
        /// resets the offset to zero, so a reader who was at the top is put back there
        /// after the inset is known. A jump, including a jump to the top, wins over that.
        func syncReading(
            topInset: CGFloat,
            bottomInset: CGFloat,
            jumpGeneration: Int,
            jumpAnchor: HeadingAnchor?,
            pinToTop: Bool,
            in textView: FerryTextView
        ) {
            requestedTopInset = topInset
            requestedBottomInset = bottomInset
            noteJump(generation: jumpGeneration, anchor: jumpAnchor)
            if pending == nil, pinToTop {
                held = .top
                heldCorrections = 0
            }
            applyPending(in: textView)
        }

        func noteJump(generation: Int, anchor: HeadingAnchor?) {
            guard jumpGeneration != generation else { return }
            jumpGeneration = generation
            held = nil
            unresolvedAttempts = 0
            if let anchor {
                pending = .heading(anchor)
            } else {
                pending = .top
            }
        }

        func applyPending(in textView: FerryTextView) {
            guard !suppress, !applying else { return }
            guard textView.bounds.width > 0, textView.bounds.height > 0 else { return }
            applying = true
            defer { applying = false }
            applyInsets(in: textView)
            guard let pending else {
                holdPlace(in: textView)
                return
            }
            switch resolved(pending, in: textView) {
            case .missing:
                self.pending = nil
                unresolvedAttempts = 0
            case .unready:
                unresolvedAttempts += 1
                if unresolvedAttempts > 30 {
                    self.pending = nil
                    unresolvedAttempts = 0
                } else {
                    textView.setNeedsLayout()
                }
            case .place(let place):
                let offset = offsetY(for: place, in: textView)
                if abs(textView.contentOffset.y - offset) > 1 {
                    textView.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
                }
                if abs(textView.contentOffset.y - offset) <= 1 {
                    self.pending = nil
                    unresolvedAttempts = 0
                    held = place
                    heldCorrections = 0
                } else {
                    unresolvedAttempts += 1
                    if unresolvedAttempts > 8 {
                        self.pending = nil
                        unresolvedAttempts = 0
                        held = place
                        heldCorrections = 0
                    } else {
                        textView.setNeedsLayout()
                    }
                }
            }
        }

        /// Asks for this document's diagrams in the colors on screen, and shows the ones already drawn.
        func showDiagrams(
            from store: DiagramStore,
            theme: DocumentTheme,
            style: UIUserInterfaceStyle,
            replaced: Bool,
            in textView: FerryTextView
        ) {
            guard replaced || diagramStyle != style else { return }
            diagramStyle = style
            let diagrams = Self.diagrams(in: textView)
            for (attachment, _) in diagrams {
                let request = DiagramRequest(source: attachment.source, theme: theme, style: style)
                attachment.request = request
                attachment.onOpen = { [weak self] drawing in
                    self?.onOpenDiagram?(OpenedDiagram(
                        drawing: drawing,
                        canvas: attachment.canvas.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)),
                        isDark: request.isDark
                    ))
                }
            }
            store.onFinish = { [weak self, weak store, weak textView] in
                guard let self, let store, let textView else { return }
                applyDiagrams(from: store, in: textView)
            }
            store.show(diagrams.compactMap(\.0.request))
            applyDiagrams(from: store, in: textView)
        }

        /// Swaps in finished diagrams. A diagram above the reader changes height, so the line at the top
        /// of the screen, or the heading that was asked for, is put back where it was.
        private func applyDiagrams(from store: DiagramStore, in textView: FerryTextView) {
            let ready = Self.diagrams(in: textView).compactMap { attachment, range in
                attachment.request.flatMap(store.outcome).flatMap { attachment.take($0) ? range : nil }
            }
            guard !ready.isEmpty else { return }

            var reading: (utf16: Int, contentY: CGFloat)?
            if pending == nil {
                if case .contentY(_, let target)? = held {
                    pending = target
                    held = nil
                } else if held == nil, textView.bounds.height > 0 {
                    let utf16 = visibleUTF16(in: textView)
                    reading = contentY(atUTF16: utf16, in: textView).map { (utf16, $0) }
                }
            }
            suppress = true
            let storage = textView.textStorage
            storage.beginEditing()
            for range in ready {
                storage.edited(.editedAttributes, range: range, changeInLength: 0)
            }
            storage.endEditing()
            // Measured before anything asks where text is. Without this, TextKit can keep counting a
            // swapped block as one empty line, and every position below it is short by the block's height.
            if let last = ready.last, let manager = textView.textLayoutManager {
                Self.layOut(through: NSMaxRange(last), in: manager)
            }
            if let reading, let moved = contentY(atUTF16: reading.utf16, in: textView) {
                let delta = moved - reading.contentY
                if abs(delta) > 0.5 {
                    textView.contentOffset.y += delta
                }
            }
            suppress = false
            textView.setNeedsLayout()
            #if DEBUG
            let drawings = Self.diagrams(in: textView).map(\.0)
            let number = DebugLaunchFixture.takeDiagramNumber { number in
                guard number <= drawings.count, case .drawn = drawings[number - 1].state else { return false }
                return true
            }
            if let number, case .drawn(let drawing) = drawings[number - 1].state {
                drawings[number - 1].onOpen?(drawing)
            }
            #endif
        }

        private static func diagrams(in textView: UITextView) -> [(DiagramAttachment, NSRange)] {
            var found: [(DiagramAttachment, NSRange)] = []
            let storage = textView.textStorage
            storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
                if let attachment = value as? DiagramAttachment {
                    found.append((attachment, range))
                }
            }
            return found
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            held = nil
        }

        func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
            held = nil
            return true
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !applying, !suppress, let textView = scrollView as? FerryTextView else { return }
            if textView.isTracking || textView.isDragging {
                held = nil
                return
            }
            applying = true
            defer { applying = false }
            holdPlace(in: textView)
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

        /// The first character below the top bar. The point is in content coordinates, like the text.
        func visibleUTF16(in textView: UITextView) -> Int {
            let point = CGPoint(
                x: textView.textContainerInset.left + textView.textContainer.lineFragmentPadding,
                y: textView.contentOffset.y + textView.adjustedContentInset.top
            )
            guard let position = textView.closestPosition(to: point) else { return 0 }
            return textView.offset(from: textView.beginningOfDocument, to: position)
        }

        private func applyInsets(in textView: UITextView) {
            let top = max(requestedTopInset, textView.safeAreaInsets.top)
            let bottom = max(requestedBottomInset, textView.safeAreaInsets.bottom)
            let insets = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
            if textView.contentInset != insets {
                let oldTop = textView.contentInset.top
                textView.contentInset = insets
                // Keep the same line under the bar when the inset changes and nobody
                // is waiting to move to a heading or back to the top.
                if pending == nil, held == nil {
                    let delta = top - oldTop
                    if abs(delta) > 0.5 {
                        textView.contentOffset.y -= delta
                    }
                }
            }
            if textView.verticalScrollIndicatorInsets != insets {
                textView.verticalScrollIndicatorInsets = insets
            }
        }

        private func holdPlace(in textView: UITextView) {
            guard let held else { return }
            let offset = offsetY(for: held, in: textView)
            guard abs(textView.contentOffset.y - offset) > 1 else { return }
            heldCorrections += 1
            // A closing sheet can put the offset back for a fraction of a second.
            // Stop if that fight never ends, so an idle reader does not keep scrolling.
            if heldCorrections > 180 {
                self.held = nil
                return
            }
            textView.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
        }

        private func offsetY(for place: HeldPlace, in textView: UITextView) -> CGFloat {
            let contentY: CGFloat?
            switch place {
            case .top:
                contentY = nil
            case .contentY(let y, _):
                contentY = y
            }
            return readingContentOffsetY(
                contentY: contentY,
                contentHeight: textView.contentSize.height,
                viewportHeight: textView.bounds.height,
                topInset: textView.adjustedContentInset.top,
                bottomInset: textView.adjustedContentInset.bottom
            )
        }

        private enum ResolvedScroll {
            case place(HeldPlace)
            case unready
            case missing
        }

        private func resolved(_ pending: PendingScroll, in textView: UITextView) -> ResolvedScroll {
            switch pending {
            case .top, .place(nil):
                return .place(.top)
            case .utf16(let offset):
                guard textView.contentSize.height > 0 else { return .unready }
                guard let contentY = contentY(atUTF16: offset, in: textView) else { return .unready }
                return .place(.contentY(contentY, pending))
            case .place(let place?):
                guard let heading = outline.heading(for: place) else { return .place(.top) }
                return resolved(.heading(heading.anchor), in: textView)
            case .heading(let anchor):
                guard let heading = outline.first(where: { $0.anchor == anchor }) else { return .missing }
                guard textView.contentSize.height > 0 else { return .unready }
                guard let contentY = contentY(atUTF16: heading.utf16Location, in: textView) else {
                    return .unready
                }
                return .place(.contentY(contentY, pending))
            }
        }

        /// Content-space Y of a UTF-16 offset. Zero is the start of the text container's
        /// content, above the container inset. Nil means the layout is not ready yet.
        private func contentY(atUTF16 utf16: Int, in textView: UITextView) -> CGFloat? {
            let length = (textView.text as NSString?)?.length ?? 0
            guard length > 0 else { return 0 }
            let clamped = min(max(utf16, 0), length)
            let probe = min(clamped, length - 1)
            if let fragmentY = fragmentTop(atUTF16: probe, in: textView) {
                return fragmentY
            }
            return caretTop(atUTF16: clamped, in: textView)
        }

        /// Top of the layout fragment, in content coordinates. The fragment frame is in the
        /// text container's coordinates, and the container sits below `textContainerInset`.
        ///
        /// Everything above the offset is laid out first. TextKit 2 only estimates the height of text it
        /// has not laid out, and it guesses one line for a code block, so a heading's place would be wrong.
        private func fragmentTop(atUTF16 utf16: Int, in textView: UITextView) -> CGFloat? {
            guard let layoutManager = textView.textLayoutManager,
                  let content = layoutManager.textContentManager,
                  let location = content.location(content.documentRange.location, offsetBy: utf16) else {
                return nil
            }
            Self.layOut(through: utf16 + 1, in: layoutManager)
            guard let fragment = layoutManager.textLayoutFragment(for: location) else { return nil }
            let state = fragment.state
            let ready = state == NSTextLayoutFragment.State.calculatedUsageBounds
                || state == NSTextLayoutFragment.State.layoutAvailable
            guard ready else { return nil }
            let frame = fragment.layoutFragmentFrame
            guard !frame.isNull, !frame.isInfinite, frame.width > 0 || frame.height > 0 else { return nil }
            return textView.textContainerInset.top + frame.minY
        }

        /// Lays out the document from its start to a UTF-16 offset. Text already laid out is not done again.
        private static func layOut(through utf16: Int, in layoutManager: NSTextLayoutManager) {
            guard let content = layoutManager.textContentManager,
                  let end = content.location(content.documentRange.location, offsetBy: utf16),
                  let range = NSTextRange(location: content.documentRange.location, end: end) else {
                return
            }
            layoutManager.ensureLayout(for: range)
        }

        /// Caret rect converted into content coordinates. Used when the fragment is not ready.
        private func caretTop(atUTF16 utf16: Int, in textView: UITextView) -> CGFloat? {
            guard let position = textView.position(from: textView.beginningOfDocument, offset: utf16),
                  let range = textView.textRange(from: position, to: position) else {
                return nil
            }
            var rect = textView.firstRect(for: range)
            let input = textView.textInputView
            if input !== textView {
                rect = textView.convert(rect, from: input)
            }
            guard !rect.isNull, !rect.isInfinite else { return nil }
            if rect == .zero, utf16 > 0 { return nil }
            return textView.contentOffset.y + rect.minY
        }

        private func selectedText(in textView: UITextView, ranges: [NSValue]) -> String {
            guard let attributed = textView.attributedText else { return "" }
            return ranges.map { value in
                DocumentTextDrawing.copyingText(from: attributed, range: value.rangeValue)
            }.joined()
        }
    }
}

extension ReadOnlyDocumentText.Coordinator {
    enum PendingScroll {
        case utf16(Int)
        case place(ReadingPlace?)
        case heading(HeadingAnchor)
        case top
    }

    /// A content position the reader asked to see. `.top` is the start of the document.
    /// A position keeps what it was found from, so it can be found again when a diagram changes height.
    enum HeldPlace {
        case top
        case contentY(CGFloat, PendingScroll)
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

    /// Copy stays on this device. A code block in the selection is copied as its source.
    override func copy(_ sender: Any?) {
        guard let attributed = attributedText else { return }
        let selected = DocumentTextDrawing.copyingText(from: attributed, range: selectedRange)
        guard !selected.isEmpty else { return }
        UIPasteboard.general.setObjects([selected], localOnly: true, expirationDate: nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !deliveringLayout else { return }
        deliveringLayout = true
        onLayout?()
        deliveringLayout = false
    }

    /// A drag on a code block or a diagram scrolls the document. Any other touch belongs to the block.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer !== panGestureRecognizer, touchHitsHostedBlock(gestureRecognizer) {
            return false
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    private func touchHitsHostedBlock(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let hit = hitTest(gestureRecognizer.location(in: self), with: nil)
        var view = hit
        while let current = view, current !== self {
            if current is HostedBlockView { return true }
            view = current.superview
        }
        return false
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

    /// Plain text for a copy. A code-block attachment contributes its source, not the placeholder character.
    static func copyingText(from attributed: NSAttributedString, range: NSRange) -> String {
        guard range.location != NSNotFound, range.location >= 0, range.length > 0, NSMaxRange(range) <= attributed.length else {
            return ""
        }
        let result = NSMutableString()
        attributed.enumerateAttributes(in: range, options: []) { attributes, subrange, _ in
            if let block = attributes[.attachment] as? HostedBlockAttachment {
                result.append(block.source)
            } else {
                result.append(attributed.attributedSubstring(from: subrange).string)
            }
        }
        return result as String
    }

    static func attributedString(from rendered: RenderedMarkdown, theme: DocumentTheme) -> NSAttributedString {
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
            if let block = run[RenderedCodeBlockAttribute.self] {
                let role = presentation?.role ?? theme.codeStyle
                let attachment = block.isMermaid
                    ? DiagramAttachment(block: block, theme: theme, role: role)
                    : CodeBlockAttachment(block: block, theme: theme, role: role)
                let piece = NSMutableAttributedString(attachment: attachment)
                let blockStyle = (style.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                blockStyle.lineBreakMode = .byClipping
                piece.addAttributes(
                    [
                        .font: font(presentation),
                        .foregroundColor: uiColor(presentation?.color ?? theme.codeText),
                        .paragraphStyle: blockStyle,
                    ],
                    range: NSRange(location: 0, length: piece.length)
                )
                result.append(piece)
                continue
            }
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

    static func monospacedFont(role: DocumentTextStyle) -> UIFont {
        let font = UIFont.preferredFont(forTextStyle: role.uiTextStyle)
        guard let monospaced = font.fontDescriptor.withDesign(.monospaced) else { return font }
        return UIFont(descriptor: monospaced, size: font.pointSize)
    }

    private static func font(_ presentation: MarkdownPresentation?) -> UIFont {
        let role = presentation?.role ?? .body
        var font = presentation?.monospaced == true
            ? monospacedFont(role: role)
            : UIFont.preferredFont(forTextStyle: role.uiTextStyle)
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
