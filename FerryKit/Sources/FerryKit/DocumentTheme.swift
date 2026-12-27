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
        headingGlow: DocumentTextGlow? = nil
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
        headingStyles: .standard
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
        selection: PaperColor.link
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
        selection: SepiaColor.link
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
        selection: NightColor.link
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
        headingGlow: DocumentTextGlow(color: GridglowColor.heading, radius: ThemeGlow.radius)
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
        headingGlow: DocumentTextGlow? = nil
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
            headingGlow: headingGlow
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
