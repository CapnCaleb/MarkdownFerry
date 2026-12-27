import Foundation

/// How one run of rendered markdown should look. The viewer turns this into a system font and color.
public struct MarkdownPresentation: Hashable, Sendable {
    public var role: DocumentTextStyle
    public var color: DocumentPaletteColor
    public var background: DocumentPaletteColor?
    public var emphasis: Bool
    public var strong: Bool
    public var strikethrough: Bool
    public var monospaced: Bool
    /// Character wrapping, for a fenced code block. Other runs wrap on words.
    public var wrapsCharacters: Bool
    public var quoteDepth: Int
    public var listDepth: Int

    public init(
        role: DocumentTextStyle,
        color: DocumentPaletteColor,
        background: DocumentPaletteColor?,
        emphasis: Bool,
        strong: Bool,
        strikethrough: Bool,
        monospaced: Bool,
        wrapsCharacters: Bool,
        quoteDepth: Int,
        listDepth: Int
    ) {
        self.role = role
        self.color = color
        self.background = background
        self.emphasis = emphasis
        self.strong = strong
        self.strikethrough = strikethrough
        self.monospaced = monospaced
        self.wrapsCharacters = wrapsCharacters
        self.quoteDepth = quoteDepth
        self.listDepth = listDepth
    }
}

/// Attribute key for ``MarkdownPresentation`` on a rendered run.
public struct MarkdownPresentationAttribute: AttributedStringKey, Sendable {
    public typealias Value = MarkdownPresentation
    public static let name = "com.caleb.markdownferry.presentation"
    public static let inherited = false
}
