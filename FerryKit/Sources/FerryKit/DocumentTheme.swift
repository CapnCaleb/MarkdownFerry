import Foundation

/// One color channel set, in the unit range, for a theme that names its own light and dark values.
public struct DocumentRGBA: Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / Double(0xFF),
            green: Double((hex >> 8) & 0xFF) / Double(0xFF),
            blue: Double(hex & 0xFF) / Double(0xFF),
            alpha: alpha
        )
    }
}

/// A color a theme can name. Semantic cases follow the system appearance. ``rgba(light:dark:)`` is for a theme that picks both.
public enum DocumentPaletteColor: Hashable, Sendable {
    case label
    case secondaryLabel
    case link
    case systemBackground
    case secondarySystemBackground
    case separator
    /// The system control tint. The automatic theme uses it for the selection highlight.
    case tint
    case rgba(light: DocumentRGBA, dark: DocumentRGBA)

    static func fixed(hex: UInt32) -> DocumentPaletteColor {
        let channel = DocumentRGBA(hex: hex)
        return .rgba(light: channel, dark: channel)
    }
}

/// A Dynamic Type text style. The point size comes from the system when the text is drawn.
public enum DocumentTextStyle: Hashable, Sendable {
    case largeTitle
    case title
    case title2
    case title3
    case headline
    case subheadline
    case body
    case callout
    case caption
    case footnote
}

/// Which text style each heading level uses.
public struct DocumentHeadingStyles: Hashable, Sendable {
    public var level1: DocumentTextStyle
    public var level2: DocumentTextStyle
    public var level3: DocumentTextStyle
    public var level4: DocumentTextStyle
    public var level5: DocumentTextStyle
    public var level6: DocumentTextStyle

    public init(
        level1: DocumentTextStyle,
        level2: DocumentTextStyle,
        level3: DocumentTextStyle,
        level4: DocumentTextStyle,
        level5: DocumentTextStyle,
        level6: DocumentTextStyle
    ) {
        self.level1 = level1
        self.level2 = level2
        self.level3 = level3
        self.level4 = level4
        self.level5 = level5
        self.level6 = level6
    }

    /// Levels below 1 use the first style. Levels above 6 use the sixth.
    public func style(level: Int) -> DocumentTextStyle {
        switch level {
        case 1:
            level1
        case 2:
            level2
        case 3:
            level3
        case 4:
            level4
        case 5:
            level5
        default:
            level6
        }
    }

    public static let standard = DocumentHeadingStyles(
        level1: .title,
        level2: .title2,
        level3: .title3,
        level4: .headline,
        level5: .subheadline,
        level6: .callout
    )
}

/// A still text shadow. The radius is in points and is not animated.
public struct DocumentTextGlow: Hashable, Sendable {
    public var color: DocumentPaletteColor
    public var radius: Double

    public init(color: DocumentPaletteColor, radius: Double) {
        self.color = color
        self.radius = radius
    }
}

/// Colors and text styles for one reading theme.
///
/// Fonts stay on Dynamic Type text styles. The point size comes from the system.
public struct DocumentTheme: Hashable, Sendable {
    public var text: DocumentPaletteColor
    public var secondaryText: DocumentPaletteColor
    public var heading: DocumentPaletteColor
    public var link: DocumentPaletteColor
    public var background: DocumentPaletteColor
    public var codeText: DocumentPaletteColor
    public var codeBackground: DocumentPaletteColor
    public var quoteBar: DocumentPaletteColor
    public var tableRule: DocumentPaletteColor
    public var separator: DocumentPaletteColor
    public var selection: DocumentPaletteColor
    public var bodyStyle: DocumentTextStyle
    public var codeStyle: DocumentTextStyle
    public var headingStyles: DocumentHeadingStyles
    /// Drawn on headings only. Nil when the theme has no shadow.
    public var headingGlow: DocumentTextGlow?
    /// Token colors for fenced code. Plain text uses ``codeText`` unless a theme names its own.
    public var codeSyntax: CodeSyntaxPalette

    public init(
        text: DocumentPaletteColor,
        secondaryText: DocumentPaletteColor,
        heading: DocumentPaletteColor,
        link: DocumentPaletteColor,
        background: DocumentPaletteColor,
        codeText: DocumentPaletteColor,
        codeBackground: DocumentPaletteColor,
        quoteBar: DocumentPaletteColor,
        tableRule: DocumentPaletteColor,
        separator: DocumentPaletteColor,
        selection: DocumentPaletteColor,
        bodyStyle: DocumentTextStyle,
        codeStyle: DocumentTextStyle,
        headingStyles: DocumentHeadingStyles,
        headingGlow: DocumentTextGlow? = nil,
        codeSyntax: CodeSyntaxPalette? = nil
    ) {
        self.text = text
        self.secondaryText = secondaryText
        self.heading = heading
        self.link = link
        self.background = background
        self.codeText = codeText
        self.codeBackground = codeBackground
        self.quoteBar = quoteBar
        self.tableRule = tableRule
        self.separator = separator
        self.selection = selection
        self.bodyStyle = bodyStyle
        self.codeStyle = codeStyle
        self.headingStyles = headingStyles
        self.headingGlow = headingGlow
        self.codeSyntax = codeSyntax ?? .monochrome(codeText)
    }

    /// System label, background, and link colors, so light and dark mode come from the device.
    public static let standard = DocumentTheme(
        text: .label,
        secondaryText: .secondaryLabel,
        heading: .label,
        link: .link,
        background: .systemBackground,
        codeText: .label,
        codeBackground: .secondarySystemBackground,
        quoteBar: .secondaryLabel,
        tableRule: .separator,
        separator: .separator,
        selection: .tint,
        bodyStyle: .body,
        codeStyle: .body,
        headingStyles: .standard,
        codeSyntax: AutomaticSyntax.palette
    )

    /// Warm off-white page and soft near-black ink.
    public static let paper = reading(
        text: PaperColor.ink,
        secondaryText: PaperColor.secondary,
        heading: PaperColor.ink,
        link: PaperColor.link,
        background: PaperColor.page,
        codeText: PaperColor.ink,
        codeBackground: PaperColor.codeBackground,
        quoteBar: PaperColor.quoteBar,
        tableRule: PaperColor.rule,
        separator: PaperColor.rule,
        selection: PaperColor.link,
        codeSyntax: PaperSyntax.palette
    )

    /// Brown ink on a sepia page.
    public static let sepia = reading(
        text: SepiaColor.ink,
        secondaryText: SepiaColor.secondary,
        heading: SepiaColor.ink,
        link: SepiaColor.link,
        background: SepiaColor.page,
        codeText: SepiaColor.ink,
        codeBackground: SepiaColor.codeBackground,
        quoteBar: SepiaColor.quoteBar,
        tableRule: SepiaColor.rule,
        separator: SepiaColor.rule,
        selection: SepiaColor.link,
        codeSyntax: SepiaSyntax.palette
    )

    /// Soft light text on deep charcoal.
    public static let night = reading(
        text: NightColor.ink,
        secondaryText: NightColor.secondary,
        heading: NightColor.heading,
        link: NightColor.link,
        background: NightColor.page,
        codeText: NightColor.ink,
        codeBackground: NightColor.codeBackground,
        quoteBar: NightColor.quoteBar,
        tableRule: NightColor.rule,
        separator: NightColor.rule,
        selection: NightColor.link,
        codeSyntax: NightSyntax.palette
    )

    /// Cool light text on a near-black blue page, cyan headings, and orange code.
    public static let gridglow = reading(
        text: GridglowColor.ink,
        secondaryText: GridglowColor.secondary,
        heading: GridglowColor.heading,
        link: GridglowColor.link,
        background: GridglowColor.page,
        codeText: GridglowColor.code,
        codeBackground: GridglowColor.codeBackground,
        quoteBar: GridglowColor.code,
        tableRule: GridglowColor.rule,
        separator: GridglowColor.rule,
        selection: GridglowColor.link,
        headingGlow: DocumentTextGlow(color: GridglowColor.heading, radius: ThemeGlow.radius),
        codeSyntax: GridglowSyntax.palette
    )

    private static func reading(
        text: DocumentPaletteColor,
        secondaryText: DocumentPaletteColor,
        heading: DocumentPaletteColor,
        link: DocumentPaletteColor,
        background: DocumentPaletteColor,
        codeText: DocumentPaletteColor,
        codeBackground: DocumentPaletteColor,
        quoteBar: DocumentPaletteColor,
        tableRule: DocumentPaletteColor,
        separator: DocumentPaletteColor,
        selection: DocumentPaletteColor,
        headingGlow: DocumentTextGlow? = nil,
        codeSyntax: CodeSyntaxPalette
    ) -> DocumentTheme {
        DocumentTheme(
            text: text,
            secondaryText: secondaryText,
            heading: heading,
            link: link,
            background: background,
            codeText: codeText,
            codeBackground: codeBackground,
            quoteBar: quoteBar,
            tableRule: tableRule,
            separator: separator,
            selection: selection,
            bodyStyle: .body,
            codeStyle: .body,
            headingStyles: .standard,
            headingGlow: headingGlow,
            codeSyntax: codeSyntax
        )
    }
}

/// Which bars and status items a reading theme wants. Automatic follows the device.
public enum ReadingChrome: Hashable, Sendable {
    case system
    case light
    case dark
}

/// The reading themes a document window can show.
///
/// The raw value is the identifier stored for the last pick. It is not the document.
public enum ReadingTheme: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case paper
    case sepia
    case night
    case gridglow

    public var id: Self { self }

    public var title: String {
        switch self {
        case .automatic:
            "Automatic"
        case .paper:
            "Paper"
        case .sepia:
            "Sepia"
        case .night:
            "Night"
        case .gridglow:
            "Gridglow"
        }
    }

    public var documentTheme: DocumentTheme {
        switch self {
        case .automatic:
            .standard
        case .paper:
            .paper
        case .sepia:
            .sepia
        case .night:
            .night
        case .gridglow:
            .gridglow
        }
    }

    public var chrome: ReadingChrome {
        switch self {
        case .automatic:
            .system
        case .paper, .sepia:
            .light
        case .night, .gridglow:
            .dark
        }
    }
}

/// One point. The halo stays a hairline when Dynamic Type is at an accessibility size.
private enum ThemeGlow {
    static let radius: Double = 1
}

private enum PaperColor {
    static let page = DocumentPaletteColor.fixed(hex: 0xF7F3EC)
    static let ink = DocumentPaletteColor.fixed(hex: 0x2A2622)
    static let secondary = DocumentPaletteColor.fixed(hex: 0x5C534A)
    static let link = DocumentPaletteColor.fixed(hex: 0x0C4A7A)
    static let codeBackground = DocumentPaletteColor.fixed(hex: 0xE8E0D2)
    static let quoteBar = DocumentPaletteColor.fixed(hex: 0x7A5430)
    static let rule = DocumentPaletteColor.fixed(hex: 0x786450)
}

private enum SepiaColor {
    static let page = DocumentPaletteColor.fixed(hex: 0xF4ECD8)
    static let ink = DocumentPaletteColor.fixed(hex: 0x443224)
    static let secondary = DocumentPaletteColor.fixed(hex: 0x705640)
    static let link = DocumentPaletteColor.fixed(hex: 0x7A3E18)
    static let codeBackground = DocumentPaletteColor.fixed(hex: 0xE4D6BA)
    static let quoteBar = DocumentPaletteColor.fixed(hex: 0x8C4E24)
    static let rule = DocumentPaletteColor.fixed(hex: 0x745838)
}

private enum NightColor {
    static let page = DocumentPaletteColor.fixed(hex: 0x1E2024)
    static let ink = DocumentPaletteColor.fixed(hex: 0xD6D2CA)
    static let secondary = DocumentPaletteColor.fixed(hex: 0xA8A49C)
    static let heading = DocumentPaletteColor.fixed(hex: 0xE4E0D8)
    static let link = DocumentPaletteColor.fixed(hex: 0x7EA8B2)
    static let codeBackground = DocumentPaletteColor.fixed(hex: 0x2C2F34)
    static let quoteBar = DocumentPaletteColor.fixed(hex: 0x7E9EA6)
    static let rule = DocumentPaletteColor.fixed(hex: 0x7C8086)
}

private enum GridglowColor {
    static let page = DocumentPaletteColor.fixed(hex: 0x080E1C)
    static let ink = DocumentPaletteColor.fixed(hex: 0xD2E0E6)
    static let secondary = DocumentPaletteColor.fixed(hex: 0x96B0BA)
    static let heading = DocumentPaletteColor.fixed(hex: 0x5AF0FF)
    static let link = DocumentPaletteColor.fixed(hex: 0x5A96FF)
    static let code = DocumentPaletteColor.fixed(hex: 0xFFA652)
    static let codeBackground = DocumentPaletteColor.fixed(hex: 0x121C34)
    static let rule = DocumentPaletteColor.fixed(hex: 0x3A8092)
}

private func syntax(
    plain: DocumentPaletteColor,
    keyword: UInt32,
    type: UInt32,
    string: UInt32,
    number: UInt32,
    comment: UInt32,
    attribute: UInt32,
    punctuation: UInt32,
    diffAdded: UInt32,
    diffRemoved: UInt32,
    diffHunk: UInt32,
    diffFile: UInt32
) -> CodeSyntaxPalette {
    CodeSyntaxPalette(
        plain: plain,
        keyword: .fixed(hex: keyword),
        type: .fixed(hex: type),
        string: .fixed(hex: string),
        number: .fixed(hex: number),
        comment: .fixed(hex: comment),
        attribute: .fixed(hex: attribute),
        punctuation: .fixed(hex: punctuation),
        diffAdded: .fixed(hex: diffAdded),
        diffRemoved: .fixed(hex: diffRemoved),
        diffHunk: .fixed(hex: diffHunk),
        diffFile: .fixed(hex: diffFile)
    )
}

private func adaptive(light: UInt32, dark: UInt32) -> DocumentPaletteColor {
    .rgba(light: DocumentRGBA(hex: light), dark: DocumentRGBA(hex: dark))
}

/// Light and dark pairs. The code background is the system secondary background, so the pairs follow appearance.
private enum AutomaticSyntax {
    static let palette = CodeSyntaxPalette(
        plain: .label,
        keyword: adaptive(light: 0x5B21B6, dark: 0xD8B4FE),
        type: adaptive(light: 0x1D4E89, dark: 0x7DD3FC),
        string: adaptive(light: 0x0F6B3A, dark: 0x86EFAC),
        number: adaptive(light: 0x9A3412, dark: 0xFDBA74),
        comment: adaptive(light: 0x4B4B55, dark: 0xC4C4CC),
        attribute: adaptive(light: 0x9D174D, dark: 0xF9A8D4),
        punctuation: adaptive(light: 0x3A3A3C, dark: 0xE4E4E7),
        diffAdded: adaptive(light: 0x166534, dark: 0x4ADE80),
        diffRemoved: adaptive(light: 0xB91C1C, dark: 0xFCA5A5),
        diffHunk: adaptive(light: 0x1E3A8A, dark: 0x93C5FD),
        diffFile: adaptive(light: 0x9A3412, dark: 0xFDBA74)
    )
}

private enum PaperSyntax {
    static let palette = syntax(
        plain: PaperColor.ink,
        keyword: 0x0B3F86,
        type: 0x7A3E12,
        string: 0x0E5C38,
        number: 0x8E1E2A,
        comment: 0x5C534A,
        attribute: 0x6A2E78,
        punctuation: 0x3E362E,
        diffAdded: 0x0E5C38,
        diffRemoved: 0x8E1E2A,
        diffHunk: 0x0B3F86,
        diffFile: 0x7A3E12
    )
}

private enum SepiaSyntax {
    static let palette = syntax(
        plain: SepiaColor.ink,
        keyword: 0x6B2A0E,
        type: 0x1E4A62,
        string: 0x1A5230,
        number: 0x8A2430,
        comment: 0x5E4A38,
        attribute: 0x6A3068,
        punctuation: 0x4A3828,
        diffAdded: 0x1A5230,
        diffRemoved: 0x8A2430,
        diffHunk: 0x1E4A62,
        diffFile: 0x6B2A0E
    )
}

private enum NightSyntax {
    static let palette = syntax(
        plain: NightColor.ink,
        keyword: 0xD7B4F8,
        type: 0x8FD4F0,
        string: 0x9DDBA4,
        number: 0xF0B090,
        comment: 0xA8A49C,
        attribute: 0xF0B0D8,
        punctuation: 0xC8C4BC,
        diffAdded: 0x8FDBA0,
        diffRemoved: 0xF0A0A0,
        diffHunk: 0x9EC8E0,
        diffFile: 0xE0C48A
    )
}

private enum GridglowSyntax {
    static let palette = syntax(
        plain: GridglowColor.code,
        keyword: 0x5AF0FF,
        type: 0x8EB6FF,
        string: 0xB6FF7A,
        number: 0xFF7AD9,
        comment: 0x9BB8C8,
        attribute: 0xFFE08A,
        punctuation: 0xD2E0E6,
        diffAdded: 0x5CFF9A,
        diffRemoved: 0xFF6B8A,
        diffHunk: 0x5AF0FF,
        diffFile: 0xFFE08A
    )
}
