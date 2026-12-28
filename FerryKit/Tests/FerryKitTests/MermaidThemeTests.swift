import Testing
@testable import FerryKit

@Test(arguments: ReadingTheme.allCases)
func aDiagramUsesTheThemesOwnColors(reading: ReadingTheme) {
    let theme = reading.documentTheme
    let mapped = MermaidThemeVariables(theme: theme)
    #expect(mapped.canvas == theme.codeBackground)
    #expect(mapped.colors["background"] == theme.codeBackground)
    #expect(mapped.colors["primaryColor"] == theme.background)
    #expect(mapped.colors["primaryTextColor"] == theme.text)
    #expect(mapped.colors["titleColor"] == theme.heading)
    #expect(mapped.colors["pie1"] == theme.codeSyntax.keyword)
    #expect(mapped.colors["pie12"] != nil && mapped.colors["git7"] != nil)
}

@Test
func gridglowDrawsNeonLinesAndTheOthersUseQuietInk() {
    #expect(MermaidThemeVariables(theme: .gridglow).colors["lineColor"] == DocumentTheme.gridglow.heading)
    #expect(MermaidThemeVariables(theme: .night).colors["lineColor"] == DocumentTheme.night.secondaryText)
    #expect(MermaidThemeVariables(theme: .paper).colors["lineColor"] == DocumentTheme.paper.secondaryText)
}
