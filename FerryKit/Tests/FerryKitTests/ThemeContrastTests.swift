import Foundation
import Testing
@testable import FerryKit

@Test func readingThemesUseDynamicTypeAndFixedThemesIgnoreAppearance() throws {
    #expect(ReadingTheme.automatic.documentTheme == .standard)
    #expect(ReadingTheme.automatic.documentTheme.text == .label)
    #expect(ReadingTheme.automatic.documentTheme.heading == .label)
    #expect(ReadingTheme.automatic.documentTheme.link == .link)
    #expect(ReadingTheme.automatic.documentTheme.background == .systemBackground)
    #expect(ReadingTheme.automatic.documentTheme.selection == .tint)
    #expect(ReadingTheme.automatic.documentTheme.headingGlow == nil)
    #expect(ReadingTheme.automatic.chrome == .system)
    #expect(ReadingTheme.paper.chrome == .light)
    #expect(ReadingTheme.sepia.chrome == .light)
    #expect(ReadingTheme.night.chrome == .dark)
    #expect(ReadingTheme.gridglow.chrome == .dark)

    for theme in ReadingTheme.allCases {
        let document = theme.documentTheme
        #expect(document.bodyStyle == .body)
        #expect(document.codeStyle == .body)
        #expect(document.headingStyles == .standard)
    }

    for theme in [ReadingTheme.paper, .sepia, .night, .gridglow] {
        let document = theme.documentTheme
        for color in [
            document.text,
            document.secondaryText,
            document.heading,
            document.link,
            document.background,
            document.codeText,
            document.codeBackground,
            document.quoteBar,
            document.tableRule,
            document.separator,
            document.selection,
        ] {
            let pair = try #require(fixedChannels(color))
            #expect(pair.light == pair.dark)
        }
    }

    let glow = try #require(ReadingTheme.gridglow.documentTheme.headingGlow)
    #expect(glow.radius > 0)
    #expect(glow.radius <= 2)
    #expect(glow.color == ReadingTheme.gridglow.documentTheme.heading)
    for theme in ReadingTheme.allCases where theme != .gridglow {
        #expect(theme.documentTheme.headingGlow == nil)
    }
}

@Test func readingThemesContrastBodyAndLink() {
    for theme in ReadingTheme.allCases {
        for dark in [false, true] {
            let document = theme.documentTheme
            let appearance = dark ? "dark" : "light"
            let body = contrast(document.text, on: document.background, dark: dark)
            let heading = contrast(document.heading, on: document.background, dark: dark)
            let code = contrast(document.codeText, on: document.codeBackground, dark: dark)
            let link = contrast(document.link, on: document.background, dark: dark)
            #expect(body >= ContrastFloor.text, "\(theme.title) \(appearance) body \(body)")
            #expect(heading >= ContrastFloor.text, "\(theme.title) \(appearance) heading \(heading)")
            #expect(code >= ContrastFloor.text, "\(theme.title) \(appearance) code \(code)")
            // A table's header row is drawn on the code background.
            let tableHeader = contrast(document.heading, on: document.codeBackground, dark: dark)
            #expect(tableHeader >= ContrastFloor.text, "\(theme.title) \(appearance) table header \(tableHeader)")
            let linkFloor = theme == .automatic ? ContrastFloor.systemLink : ContrastFloor.text
            #expect(link >= linkFloor, "\(theme.title) \(appearance) link \(link)")
        }
    }
}

@Test func syntaxColorsContrastWithTheCodeBackgroundAndAutomaticAdapts() throws {
    for theme in ReadingTheme.allCases {
        for dark in [false, true] {
            let document = theme.documentTheme
            let appearance = dark ? "dark" : "light"
            for kind in CodeTokenKind.allCases {
                let ratio = contrast(document.codeSyntax.color(for: kind), on: document.codeBackground, dark: dark)
                #expect(ratio >= ContrastFloor.text, "\(theme.title) \(appearance) \(kind) \(ratio)")
            }
        }
    }

    for kind in CodeTokenKind.allCases {
        let color = ReadingTheme.automatic.documentTheme.codeSyntax.color(for: kind)
        let light = try #require(semanticColor(color, dark: false))
        let dark = try #require(semanticColor(color, dark: true))
        let adapts = light.red != dark.red || light.green != dark.green || light.blue != dark.blue
        #expect(adapts, "automatic \(kind)")
    }

    for theme in [ReadingTheme.paper, .sepia, .night, .gridglow] {
        for kind in CodeTokenKind.allCases {
            let pair = try #require(fixedChannels(theme.documentTheme.codeSyntax.color(for: kind)))
            #expect(pair.light == pair.dark, "\(theme.title) \(kind)")
        }
    }
}

/// WCAG 2 contrast floors. Body text aims for AA. The automatic theme's link is the system link color.
private enum ContrastFloor {
    static let text = 4.5
    /// The system link blue, underlined, on a light page. It clears the large-text bar.
    static let systemLink = 3.0
}

private struct ContrastRGB {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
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

    var luminance: Double {
        func linear(_ channel: Double) -> Double {
            if channel <= 0.04045 {
                return channel / 12.92
            }
            return pow((channel + 0.055) / 1.055, 2.4)
        }
        return (0.2126 * linear(red)) + (0.7152 * linear(green)) + (0.0722 * linear(blue))
    }
}

/// sRGB components of the iOS semantic colors the automatic theme names.
private func semanticColor(_ color: DocumentPaletteColor, dark: Bool) -> ContrastRGB? {
    switch color {
    case .rgba(let light, let darkChannel):
        let channel = dark ? darkChannel : light
        return ContrastRGB(red: channel.red, green: channel.green, blue: channel.blue, alpha: channel.alpha)
    case .label:
        return dark ? ContrastRGB(hex: 0xFFFFFF) : ContrastRGB(hex: 0x000000)
    case .secondaryLabel:
        if dark {
            return ContrastRGB(red: 235.0 / 255, green: 235.0 / 255, blue: 245.0 / 255, alpha: 0.6)
        }
        return ContrastRGB(red: 60.0 / 255, green: 60.0 / 255, blue: 67.0 / 255, alpha: 0.6)
    case .link, .tint:
        return dark ? ContrastRGB(hex: 0x0A84FF) : ContrastRGB(hex: 0x007AFF)
    case .systemBackground:
        return dark ? ContrastRGB(hex: 0x000000) : ContrastRGB(hex: 0xFFFFFF)
    case .secondarySystemBackground:
        return dark ? ContrastRGB(hex: 0x1C1C1E) : ContrastRGB(hex: 0xF2F2F7)
    case .separator:
        if dark {
            return ContrastRGB(red: 84.0 / 255, green: 84.0 / 255, blue: 88.0 / 255, alpha: 0.6)
        }
        return ContrastRGB(red: 60.0 / 255, green: 60.0 / 255, blue: 67.0 / 255, alpha: 0.29)
    }
}

private func contrast(_ foreground: DocumentPaletteColor, on background: DocumentPaletteColor, dark: Bool) -> Double {
    let backdrop = flatten(semanticColor(background, dark: dark) ?? ContrastRGB(hex: 0x000000))
    let ink = semanticColor(foreground, dark: dark) ?? ContrastRGB(hex: 0x000000)
    let painted = composite(ink, over: backdrop)
    let lighter = max(painted.luminance, backdrop.luminance)
    let darker = min(painted.luminance, backdrop.luminance)
    return (lighter + 0.05) / (darker + 0.05)
}

private func flatten(_ color: ContrastRGB) -> ContrastRGB {
    composite(color, over: ContrastRGB(hex: 0x000000))
}

private func composite(_ color: ContrastRGB, over background: ContrastRGB) -> ContrastRGB {
    let alpha = color.alpha
    return ContrastRGB(
        red: (color.red * alpha) + (background.red * (1 - alpha)),
        green: (color.green * alpha) + (background.green * (1 - alpha)),
        blue: (color.blue * alpha) + (background.blue * (1 - alpha))
    )
}

private func fixedChannels(_ color: DocumentPaletteColor) -> (light: DocumentRGBA, dark: DocumentRGBA)? {
    if case .rgba(let light, let dark) = color {
        return (light, dark)
    }
    return nil
}
