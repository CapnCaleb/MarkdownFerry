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
}

/// A color a theme can name. Semantic cases follow the system appearance. ``rgba(light:dark:)`` is for a theme that picks both.
public enum DocumentPaletteColor: Hashable, Sendable {
    case label
    case secondaryLabel
    case link
    case systemBackground
    case secondarySystemBackground
    case separator
    case rgba(light: DocumentRGBA, dark: DocumentRGBA)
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

/// Colors and text styles for one reading theme. Step 7 adds more values of this type.
public struct DocumentTheme: Hashable, Sendable {
    public var text: DocumentPaletteColor
    public var secondaryText: DocumentPaletteColor
    public var link: DocumentPaletteColor
    public var background: DocumentPaletteColor
    public var codeBackground: DocumentPaletteColor
    public var separator: DocumentPaletteColor
    public var bodyStyle: DocumentTextStyle
    public var codeStyle: DocumentTextStyle
    public var headingStyles: DocumentHeadingStyles

    public init(
        text: DocumentPaletteColor,
        secondaryText: DocumentPaletteColor,
        link: DocumentPaletteColor,
        background: DocumentPaletteColor,
        codeBackground: DocumentPaletteColor,
        separator: DocumentPaletteColor,
        bodyStyle: DocumentTextStyle,
        codeStyle: DocumentTextStyle,
        headingStyles: DocumentHeadingStyles
    ) {
        self.text = text
        self.secondaryText = secondaryText
        self.link = link
        self.background = background
        self.codeBackground = codeBackground
        self.separator = separator
        self.bodyStyle = bodyStyle
        self.codeStyle = codeStyle
        self.headingStyles = headingStyles
    }

    /// System label, background, and link colors, so light and dark mode come from the device.
    public static let standard = DocumentTheme(
        text: .label,
        secondaryText: .secondaryLabel,
        link: .link,
        background: .systemBackground,
        codeBackground: .secondarySystemBackground,
        separator: .separator,
        bodyStyle: .body,
        codeStyle: .body,
        headingStyles: .standard
    )
}
