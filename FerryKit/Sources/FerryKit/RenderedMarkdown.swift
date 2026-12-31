import Foundation
import Markdown

/// Markdown parsed into an attributed string and a heading outline.
///
/// Parsing uses Apple's swift-markdown package with its default CommonMark and GFM options.
/// Images are alt-text placeholders. Their sources are not stored and nothing is fetched.
public struct RenderedMarkdown: Hashable, Sendable {
    public var content: AttributedString
    public var outline: [MarkdownHeading]

    public var plainText: String {
        String(content.characters)
    }

    public init(markdown: String, theme: DocumentTheme = .standard) {
        var builder = MarkdownBuilder(theme: theme)
        builder.render(Markdown.Document(parsing: markdown))
        content = builder.content
        outline = builder.outline
    }
}

private enum MarkdownMarkers {
    static let image = "Image"
    static let imagePrefix = "Image: "
    static let bullet = "• "
    static let taskOpen = "☐ "
    static let taskDone = "☑ "
    static let quoteBar = "│ "
    static let rule = "⸻"
    static let emptyHeading = "Heading"
    /// Stands in for a code block or a table. The text view replaces it with a scrolling attachment.
    /// One UTF-16 unit, so heading offsets stay aligned with the text storage.
    static let hostedBlock = "\u{FFFC}"
}

private struct MarkdownContext {
    var theme: DocumentTheme
    var role: DocumentTextStyle
    var color: DocumentPaletteColor
    var background: DocumentPaletteColor?
    var emphasis = false
    var strong = false
    var strikethrough = false
    var monospaced = false
    var wrapsCharacters = false
    var quoteDepth = 0
    var listDepth = 0
    var collapseBreaks = false
    var glow: DocumentTextGlow?

    init(theme: DocumentTheme) {
        self.theme = theme
        role = theme.bodyStyle
        color = theme.text
    }

    var presentation: MarkdownPresentation {
        MarkdownPresentation(
            role: role,
            color: color,
            background: background,
            emphasis: emphasis,
            strong: strong,
            strikethrough: strikethrough,
            monospaced: monospaced,
            wrapsCharacters: wrapsCharacters,
            quoteDepth: quoteDepth,
            listDepth: listDepth,
            glow: glow
        )
    }

    func inlineRoot() -> MarkdownContext {
        var copy = self
        copy.role = theme.bodyStyle
        copy.color = theme.text
        copy.background = nil
        copy.emphasis = false
        copy.strong = false
        copy.strikethrough = false
        copy.monospaced = false
        copy.wrapsCharacters = false
        copy.collapseBreaks = false
        copy.glow = nil
        return copy
    }

    func blockContinuation() -> MarkdownContext {
        var copy = inlineRoot()
        copy.color = theme.secondaryText
        return copy
    }

    func heading(_ level: Int) -> MarkdownContext {
        var copy = inlineRoot()
        copy.role = theme.headingStyles.style(level: level)
        copy.color = theme.heading
        copy.strong = true
        copy.glow = theme.headingGlow
        return copy
    }

    func code(wrapping: Bool) -> MarkdownContext {
        var copy = inlineRoot()
        copy.role = theme.codeStyle
        copy.color = theme.codeText
        copy.monospaced = true
        copy.background = theme.codeBackground
        copy.wrapsCharacters = wrapping
        return copy
    }
}

private struct MarkdownBuilder {
    var content = AttributedString()
    var outline: [MarkdownHeading] = []
    var theme: DocumentTheme
    private var utf16 = 0
    private var atLineStart = true
    private var lastPresentation: MarkdownPresentation
    private var headingOccurrences: [OccurrenceKey: Int] = [:]

    init(theme: DocumentTheme) {
        self.theme = theme
        lastPresentation = MarkdownContext(theme: theme).presentation
    }

    mutating func render(_ document: Markdown.Document) {
        renderBlocks(document, context: MarkdownContext(theme: theme), loose: true)
    }

    private mutating func renderBlocks(_ markup: Markup, context: MarkdownContext, loose: Bool) {
        var started = false
        for child in children(of: markup) {
            if started {
                breakLine(loose: loose, continuing: context)
            }
            renderBlock(child, context: context)
            started = true
        }
    }

    private mutating func renderBlock(_ markup: Markup, context: MarkdownContext) {
        if let heading = markup as? Heading {
            renderHeading(heading, context: context)
        } else if let paragraph = markup as? Paragraph {
            renderInlines(paragraph, context: context.inlineRoot())
        } else if let code = markup as? CodeBlock {
            var text = code.code
            if text.hasSuffix("\n") {
                text.removeLast()
            }
            appendCodeBlock(text, fence: code.language, context: context)
        } else if let quote = markup as? BlockQuote {
            var nested = context
            nested.quoteDepth += 1
            renderBlocks(quote, context: nested, loose: true)
        } else if let list = markup as? UnorderedList {
            renderUnordered(list, context: context)
        } else if let list = markup as? OrderedList {
            renderOrdered(list, context: context)
        } else if let table = markup as? Markdown.Table {
            renderTable(table, context: context)
        } else if markup is ThematicBreak {
            var rule = context.inlineRoot()
            rule.color = theme.separator
            append(MarkdownMarkers.rule, context: rule)
        } else if let html = markup as? HTMLBlock {
            append(trimmingOneTrailingNewline(html.rawHTML), context: context.inlineRoot())
        } else if markup.childCount > 0 {
            renderBlocks(markup, context: context, loose: true)
        } else if let plain = markup as? any PlainTextConvertibleMarkup {
            append(plain.plainText, context: context.inlineRoot())
        }
    }

    private mutating func renderHeading(_ heading: Heading, context: MarkdownContext) {
        let location = utf16
        let title = headingTitle(heading)
        let key = OccurrenceKey(level: heading.level, title: title)
        let occurrence = headingOccurrences[key, default: 0]
        headingOccurrences[key] = occurrence + 1
        renderInlines(heading, context: context.heading(heading.level))
        outline.append(
            MarkdownHeading(
                anchor: HeadingAnchor(level: heading.level, title: title, occurrence: occurrence),
                utf16Location: location,
                utf16Length: utf16 - location
            )
        )
    }

    private mutating func renderUnordered(_ list: UnorderedList, context: MarkdownContext) {
        var started = false
        for child in children(of: list) {
            guard let item = child as? ListItem else { continue }
            if started {
                breakLine(loose: false, continuing: context)
            }
            let marker = taskMarker(item.checkbox) ?? MarkdownMarkers.bullet
            renderListItem(item, marker: marker, context: context)
            started = true
        }
    }

    private mutating func renderOrdered(_ list: OrderedList, context: MarkdownContext) {
        var started = false
        var number = list.startIndex
        for child in children(of: list) {
            guard let item = child as? ListItem else { continue }
            if started {
                breakLine(loose: false, continuing: context)
            }
            let marker = taskMarker(item.checkbox) ?? "\(number). "
            if item.checkbox == nil, number < .max {
                number += 1
            }
            renderListItem(item, marker: marker, context: context)
            started = true
        }
    }

    private mutating func renderListItem(_ item: ListItem, marker: String, context: MarkdownContext) {
        append(marker, context: context.inlineRoot())
        var first = true
        for child in children(of: item) {
            if let unordered = child as? UnorderedList {
                if !atLineStart {
                    breakLine(loose: false, continuing: context)
                }
                var nested = context
                nested.listDepth += 1
                renderUnordered(unordered, context: nested)
                first = false
                continue
            }
            if let ordered = child as? OrderedList {
                if !atLineStart {
                    breakLine(loose: false, continuing: context)
                }
                var nested = context
                nested.listDepth += 1
                renderOrdered(ordered, context: nested)
                first = false
                continue
            }
            if !first {
                breakLine(loose: false, continuing: context)
            }
            renderBlock(child, context: context)
            first = false
        }
    }

    private mutating func renderTable(_ table: Markdown.Table, context: MarkdownContext) {
        let rendered = RenderedTable(
            columns: table.columnAlignments.map { alignment in
                switch alignment {
                case .left: .left
                case .center: .center
                case .right: .right
                case nil: .natural
                }
            },
            header: tableCells(table.head, header: true),
            rows: children(of: table.body).map { tableCells($0, header: false) }
        )
        var piece = AttributedString(MarkdownMarkers.hostedBlock)
        piece[RenderedTableAttribute.self] = rendered
        appendHostedBlock(piece, presentation: context.inlineRoot().presentation, context: context)
    }

    /// Every cell keeps its own column. The parser merges an empty cell written `||` into the one before it,
    /// which GitHub does not, and a merged cell would leave the rest of its row under the wrong headings.
    private func tableCells(_ row: any Markup, header: Bool) -> [AttributedString] {
        children(of: row).map { cell in
            var context = MarkdownContext(theme: theme)
            context.collapseBreaks = true
            if header {
                context.strong = true
                context.color = theme.heading
            }
            var builder = MarkdownBuilder(theme: theme)
            builder.renderInlines(cell, context: context)
            return builder.content
        }
    }

    private mutating func renderInlines(_ markup: Markup, context: MarkdownContext) {
        for child in children(of: markup) {
            renderInline(child, context: context)
        }
    }

    private mutating func renderInline(_ markup: Markup, context: MarkdownContext) {
        if let text = markup as? Markdown.Text {
            append(text.string, context: context)
        } else if markup is SoftBreak {
            append(" ", context: context)
        } else if markup is LineBreak {
            append(context.collapseBreaks ? " " : "\n", context: context)
        } else if let code = markup as? InlineCode {
            append(code.code, context: context.code(wrapping: false))
        } else if let emphasis = markup as? Emphasis {
            var nested = context
            nested.emphasis = true
            renderInlines(emphasis, context: nested)
        } else if let strong = markup as? Strong {
            var nested = context
            nested.strong = true
            renderInlines(strong, context: nested)
        } else if let strike = markup as? Strikethrough {
            var nested = context
            nested.strikethrough = true
            renderInlines(strike, context: nested)
        } else if let link = markup as? Link {
            let start = content.endIndex
            renderInlines(link, context: context)
            if let destination = link.destination, let url = webURL(destination), start < content.endIndex {
                content[start..<content.endIndex].link = url
            }
        } else if let image = markup as? Markdown.Image {
            append(imageLabel(image), context: context)
        } else if let html = markup as? InlineHTML {
            append(html.rawHTML, context: context)
        } else if let symbol = markup as? SymbolLink {
            if let destination = symbol.destination, !destination.isEmpty {
                append(destination, context: context)
            }
        } else if markup.childCount > 0 {
            renderInlines(markup, context: context)
        } else if let plain = markup as? any PlainTextConvertibleMarkup {
            append(plain.plainText, context: context)
        }
    }

    private mutating func appendCodeBlock(_ source: String, fence: String?, context: MarkdownContext) {
        let highlight = CodeHighlighter.highlight(source, languageTag: fence)
        let block = RenderedCodeBlock(
            source: source,
            language: highlight.language,
            caption: CodeLanguage.caption(from: fence),
            tokens: highlight.tokens,
            isMermaid: CodeLanguage.isMermaid(fence: fence)
        )
        var piece = AttributedString(MarkdownMarkers.hostedBlock)
        piece[RenderedCodeBlockAttribute.self] = block
        appendHostedBlock(piece, presentation: context.code(wrapping: false).presentation, context: context)
    }

    private mutating func appendHostedBlock(
        _ block: AttributedString,
        presentation: MarkdownPresentation,
        context: MarkdownContext
    ) {
        writeLineStart(context)
        var piece = block
        piece[MarkdownPresentationAttribute.self] = presentation
        content.append(piece)
        utf16 += 1
        atLineStart = false
        lastPresentation = context.blockContinuation().presentation
    }

    private mutating func append(_ string: String, context: MarkdownContext) {
        var line = ""
        for character in string {
            if character == "\n" {
                if line.isEmpty {
                    writeLineStart(context)
                } else {
                    write(line, context: context)
                    line.removeAll(keepingCapacity: true)
                }
                appendRaw("\n", context.presentation)
                atLineStart = true
            } else {
                line.append(character)
            }
        }
        if !line.isEmpty {
            write(line, context: context)
        }
    }

    private mutating func write(_ line: String, context: MarkdownContext) {
        guard !line.isEmpty else { return }
        writeLineStart(context)
        appendRaw(line, context.presentation)
    }

    private mutating func writeLineStart(_ context: MarkdownContext) {
        guard atLineStart else { return }
        atLineStart = false
        guard context.quoteDepth > 0 else { return }
        let bars = String(repeating: MarkdownMarkers.quoteBar, count: context.quoteDepth)
        var bar = context
        bar.color = theme.quoteBar
        bar.background = nil
        bar.emphasis = false
        bar.strong = false
        bar.strikethrough = false
        bar.monospaced = false
        bar.glow = nil
        appendRaw(bars, bar.presentation)
    }

    private mutating func appendRaw(_ string: String, _ presentation: MarkdownPresentation) {
        guard !string.isEmpty else { return }
        var piece = AttributedString(string)
        piece[MarkdownPresentationAttribute.self] = presentation
        content.append(piece)
        utf16 += string.utf16.count
        lastPresentation = presentation
    }

    private mutating func breakLine(loose: Bool, continuing context: MarkdownContext) {
        appendRaw("\n", lastPresentation)
        atLineStart = true
        guard loose else { return }
        let blank = context.blockContinuation()
        writeLineStart(blank)
        appendRaw("\n", blank.presentation)
        atLineStart = true
    }
}

private struct OccurrenceKey: Hashable {
    var level: Int
    var title: String
}

private func children(of markup: Markup) -> [any Markup] {
    (0..<markup.childCount).compactMap { markup.child(at: $0) }
}

private func headingTitle(_ heading: Heading) -> String {
    let title = inlinePlain(heading).trimmingCharacters(in: .whitespacesAndNewlines)
    return title.isEmpty ? MarkdownMarkers.emptyHeading : title
}

private func imageLabel(_ image: Markdown.Image) -> String {
    let alt = inlinePlain(image).trimmingCharacters(in: .whitespacesAndNewlines)
    if alt.isEmpty {
        return MarkdownMarkers.image
    }
    return MarkdownMarkers.imagePrefix + alt
}

private func inlinePlain(_ markup: Markup) -> String {
    var text = ""
    for child in children(of: markup) {
        if let literal = child as? Markdown.Text {
            text += literal.string
        } else if let code = child as? InlineCode {
            text += code.code
        } else if let html = child as? InlineHTML {
            text += html.rawHTML
        } else if child is SoftBreak || child is LineBreak {
            text += " "
        } else if let image = child as? Markdown.Image {
            text += imageLabel(image)
        } else if let symbol = child as? SymbolLink {
            text += symbol.destination ?? ""
        } else {
            text += inlinePlain(child)
        }
    }
    return text
}

private func taskMarker(_ checkbox: Checkbox?) -> String? {
    switch checkbox {
    case .checked:
        MarkdownMarkers.taskDone
    case .unchecked:
        MarkdownMarkers.taskOpen
    case nil:
        nil
    }
}

private func trimmingOneTrailingNewline(_ text: String) -> String {
    guard text.hasSuffix("\n") else { return text }
    return String(text.dropLast())
}

private func webURL(_ destination: String) -> URL? {
    guard let url = URL(string: destination), let scheme = url.scheme?.lowercased() else { return nil }
    guard scheme == "http" || scheme == "https" else { return nil }
    return url
}
