import Foundation
import Testing
@testable import FerryKit

@Test func headingsBecomeAnIndentedOutline() {
    let rendered = RenderedMarkdown(markdown: """
    # One

    Intro

    ## Two

    ### Three
    """)
    #expect(rendered.plainText == "One\n\nIntro\n\nTwo\n\nThree")
    #expect(rendered.outline.map(\.level) == [1, 2, 3])
    #expect(rendered.outline.map(\.title) == ["One", "Two", "Three"])
    #expect(rendered.outline.map(\.utf16Location) == [0, 12, 17])
    #expect(rendered.outline[0].anchor.occurrence == 0)
    let title = presentation(in: rendered, containing: "One")
    #expect(title?.role == .title)
    #expect(title?.strong == true)
}

@Test func duplicateHeadingsKeepSeparateAnchorsAndAnEmptyHeadingHasAName() {
    let rendered = RenderedMarkdown(markdown: """
    # Same

    # Same

    # 
    """)
    #expect(rendered.outline.map(\.title) == ["Same", "Same", "Heading"])
    #expect(rendered.outline.map(\.anchor.occurrence) == [0, 1, 0])
    #expect(rendered.outline[0].anchor != rendered.outline[1].anchor)
}

@Test func inlineStylesCodeQuotesListsAndBreaks() {
    let rendered = RenderedMarkdown(markdown: """
    A *em* **bo** ~~gone~~ `code`

    > Quoted

    - [ ] Open
    - [x] Done
    - Plain

    2. Two
    3. Next

    ---
    """)
    #expect(rendered.plainText.contains("A em bo gone code"))
    #expect(!rendered.plainText.contains("`"))
    #expect(!rendered.plainText.contains("*"))
    #expect(rendered.plainText.contains("│ Quoted"))
    #expect(rendered.plainText.contains("☐ Open\n☑ Done\n• Plain"))
    #expect(rendered.plainText.contains("2. Two\n3. Next"))
    #expect(rendered.plainText.contains("⸻"))

    #expect(presentation(in: rendered, containing: "em")?.emphasis == true)
    #expect(presentation(in: rendered, containing: "bo")?.strong == true)
    #expect(presentation(in: rendered, containing: "gone")?.strikethrough == true)
    let code = presentation(in: rendered, containing: "code")
    #expect(code?.monospaced == true)
    #expect(code?.background == .secondarySystemBackground)
    #expect(code?.wrapsCharacters == false)
    #expect(presentation(in: rendered, containing: "Quoted")?.quoteDepth == 1)
}

@Test func fencedCodeIsHighlightedAndDropsTheFence() throws {
    let rendered = RenderedMarkdown(markdown: """
    ```swift
    let value = 1
    ```
    """)
    #expect(rendered.plainText == "\u{FFFC}")
    #expect(!rendered.plainText.contains("swift"))
    let block = try #require(codeBlock(in: rendered))
    #expect(block.source == "let value = 1")
    #expect(block.language == .swift)
    #expect(block.caption == "Swift")
    #expect(block.tokens.contains { $0.kind == .keyword })
    let code = codePresentation(in: rendered)
    #expect(code?.monospaced == true)
    #expect(code?.wrapsCharacters == false)
    #expect(code?.background == DocumentTheme.standard.codeBackground)
}

@Test func aHeadingAfterACodeBlockCountsTheBlockAsOneCharacter() {
    let rendered = RenderedMarkdown(markdown: """
    # One

    ```swift
    let value = 1
    ```

    # Two
    """)
    #expect(rendered.outline.map(\.title) == ["One", "Two"])
    #expect(rendered.outline[0].utf16Location == 0)
    #expect(rendered.outline[1].utf16Location == 8)
    #expect(rendered.plainText == "One\n\n\u{FFFC}\n\nTwo")
}

@Test func nestedListIndentsByDepth() {
    let rendered = RenderedMarkdown(markdown: """
    - Outer
      - Inner
    """)
    #expect(rendered.plainText == "• Outer\n• Inner")
    #expect(presentation(in: rendered, containing: "Outer")?.listDepth == 0)
    #expect(presentation(in: rendered, containing: "Inner")?.listDepth == 1)
}

@Test func tablesStayOnReadableRows() {
    let rendered = RenderedMarkdown(markdown: """
    | Name | Count |
    | --- | --- |
    | Ada | 1 |
    """)
    #expect(rendered.plainText == "Name | Count\nAda | 1")
    #expect(presentation(in: rendered, containing: "Name")?.strong == true)
    #expect(presentation(in: rendered, containing: "Ada")?.strong == false)
}

@Test func linksOpenOnlyForWebSchemesAndImagesStayPlaceholders() {
    let rendered = RenderedMarkdown(markdown: """
    [Docs](https://example.com/docs)
    [Script](javascript:alert(1))
    [Local](notes.md)
    ![Cat](https://example.com/cat.png)
    ![](https://example.com/empty.png)
    """)
    #expect(rendered.plainText.contains("Docs"))
    #expect(rendered.plainText.contains("Image: Cat"))
    #expect(rendered.plainText.contains("Image"))
    #expect(!rendered.plainText.contains("example.com"))
    #expect(!rendered.plainText.contains("cat.png"))
    #expect(link(in: rendered, containing: "Docs") == URL(string: "https://example.com/docs"))
    #expect(link(in: rendered, containing: "Script") == nil)
    #expect(link(in: rendered, containing: "Local") == nil)
}

@Test func htmlIsKeptAsTextAndASoftBreakIsASpace() {
    let rendered = RenderedMarkdown(markdown: """
    Hello
    world

    See <b>x</b> now
    """)
    #expect(rendered.plainText.hasPrefix("Hello world"))
    #expect(rendered.plainText.contains("<b>"))
    #expect(rendered.plainText.contains("x"))
}

@Test func aThemeIsBakedIntoEachRun() {
    let text = DocumentPaletteColor.rgba(
        light: DocumentRGBA(red: 1, green: 0, blue: 0, alpha: 1),
        dark: DocumentRGBA(red: 0, green: 0, blue: 1, alpha: 1)
    )
    let heading = DocumentPaletteColor.rgba(
        light: DocumentRGBA(red: 0, green: 1, blue: 0, alpha: 1),
        dark: DocumentRGBA(red: 0, green: 1, blue: 0, alpha: 1)
    )
    let codeText = DocumentPaletteColor.rgba(
        light: DocumentRGBA(red: 0, green: 0, blue: 1, alpha: 1),
        dark: DocumentRGBA(red: 0, green: 0, blue: 1, alpha: 1)
    )
    let quote = DocumentPaletteColor.rgba(
        light: DocumentRGBA(red: 1, green: 1, blue: 0, alpha: 1),
        dark: DocumentRGBA(red: 1, green: 1, blue: 0, alpha: 1)
    )
    let rule = DocumentPaletteColor.rgba(
        light: DocumentRGBA(red: 1, green: 0, blue: 1, alpha: 1),
        dark: DocumentRGBA(red: 1, green: 0, blue: 1, alpha: 1)
    )
    let glow = DocumentTextGlow(color: heading, radius: 1)
    let theme = DocumentTheme(
        text: text,
        secondaryText: .secondaryLabel,
        heading: heading,
        link: .link,
        background: .systemBackground,
        codeText: codeText,
        codeBackground: .secondarySystemBackground,
        quoteBar: quote,
        tableRule: rule,
        separator: .separator,
        selection: .tint,
        bodyStyle: .callout,
        codeStyle: .footnote,
        headingStyles: DocumentHeadingStyles(
            level1: .largeTitle,
            level2: .title2,
            level3: .title3,
            level4: .headline,
            level5: .subheadline,
            level6: .caption
        ),
        headingGlow: glow
    )
    let rendered = RenderedMarkdown(markdown: """
    # Title

    Body `inline`

    ```
    block
    ```

    > Quote

    | A | B |
    | --- | --- |
    | c | d |
    """, theme: theme)
    let title = presentation(in: rendered, containing: "Title")
    #expect(title?.role == .largeTitle)
    #expect(title?.color == heading)
    #expect(title?.glow == glow)
    #expect(presentation(in: rendered, containing: "Body")?.role == .callout)
    #expect(presentation(in: rendered, containing: "Body")?.color == text)
    #expect(presentation(in: rendered, containing: "Body")?.glow == nil)
    let inline = presentation(in: rendered, containing: "inline")
    #expect(inline?.color == codeText)
    #expect(inline?.background == .secondarySystemBackground)
    #expect(inline?.wrapsCharacters == false)
    let block = codePresentation(in: rendered)
    #expect(block?.color == codeText)
    #expect(block?.background == theme.codeBackground)
    #expect(block?.wrapsCharacters == false)
    #expect(codeBlock(in: rendered)?.source == "block")
    #expect(codeBlock(in: rendered)?.language == nil)
    #expect(presentation(in: rendered, containing: "│")?.color == quote)
    #expect(presentation(in: rendered, containing: "│")?.glow == nil)
    #expect(presentation(in: rendered, containing: " | ")?.color == rule)
    #expect(presentation(in: rendered, containing: " | ")?.strong == false)
    #expect(presentation(in: rendered, containing: "A")?.strong == true)
}

@Test func gridglowHeadingsCarryAGlowAndOtherThemesDoNot() {
    let glowing = RenderedMarkdown(markdown: "# Title\n\nBody", theme: .gridglow)
    #expect(presentation(in: glowing, containing: "Title")?.glow == DocumentTheme.gridglow.headingGlow)
    #expect(presentation(in: glowing, containing: "Title")?.color == DocumentTheme.gridglow.heading)
    #expect(presentation(in: glowing, containing: "Body")?.glow == nil)
    let paper = RenderedMarkdown(markdown: "# Title", theme: .paper)
    #expect(presentation(in: paper, containing: "Title")?.glow == nil)
    #expect(presentation(in: paper, containing: "Title")?.color == DocumentTheme.paper.heading)
}

@Test func readingPlaceFollowsTheHeadingAndFallsBackByIndex() {
    let rendered = RenderedMarkdown(markdown: """
    Before

    # Alpha

    # Beta
    """)
    let outline = rendered.outline
    #expect(outline.place(atUTF16: 0) == nil)
    #expect(outline.place(atUTF16: outline[0].utf16Location)?.anchor == outline[0].anchor)
    #expect(outline.place(atUTF16: outline[1].utf16Location - 1)?.anchor == outline[0].anchor)
    #expect(outline.place(atUTF16: outline[1].utf16Location)?.anchor == outline[1].anchor)

    let moved = ReadingPlace(anchor: outline[1].anchor, index: 0)
    #expect(outline.heading(for: moved)?.anchor == outline[1].anchor)
    let missing = ReadingPlace(
        anchor: HeadingAnchor(level: 9, title: "Gone", occurrence: 0),
        index: 1
    )
    #expect(outline.heading(for: missing)?.anchor == outline[1].anchor)
    #expect([MarkdownHeading]().heading(for: missing) == nil)
    #expect([MarkdownHeading]().place(atUTF16: 0) == nil)
}

private func presentation(in rendered: RenderedMarkdown, containing word: String) -> MarkdownPresentation? {
    for run in rendered.content.runs {
        let text = String(rendered.content[run.range].characters)
        if text.contains(word) {
            return run[MarkdownPresentationAttribute.self]
        }
    }
    return nil
}

private func codeBlock(in rendered: RenderedMarkdown) -> RenderedCodeBlock? {
    for run in rendered.content.runs {
        if let block = run[RenderedCodeBlockAttribute.self] {
            return block
        }
    }
    return nil
}

private func codePresentation(in rendered: RenderedMarkdown) -> MarkdownPresentation? {
    for run in rendered.content.runs {
        if run[RenderedCodeBlockAttribute.self] != nil {
            return run[MarkdownPresentationAttribute.self]
        }
    }
    return nil
}

private func link(in rendered: RenderedMarkdown, containing word: String) -> URL? {
    for run in rendered.content.runs {
        let text = String(rendered.content[run.range].characters)
        if text.contains(word) {
            return run.link
        }
    }
    return nil
}

@Test
func aMermaidFenceIsMarkedAndKeepsItsSource() throws {
    let source = "flowchart TD\n    A --> B"
    for tag in ["mermaid", "Mermaid", "mermaid {theme: dark}"] {
        let rendered = RenderedMarkdown(markdown: "# A\n\n```\(tag)\n\(source)\n```\n\n# B")
        let block = try #require(rendered.content.runs.compactMap { $0[RenderedCodeBlockAttribute.self] }.first)
        #expect(block.isMermaid)
        #expect(block.source == source)
        #expect(block.tokens.isEmpty)
        // One character stands in for the diagram: "A", two newlines, it, and two more.
        #expect(rendered.outline.last?.utf16Location == 6)
    }
    let plain = RenderedMarkdown(markdown: "```swift\nlet mermaid = 1\n```")
    #expect(plain.content.runs.compactMap { $0[RenderedCodeBlockAttribute.self] }.allSatisfy { !$0.isMermaid })
}
