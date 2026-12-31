import CoreGraphics
import Foundation
import Testing
@testable import FerryKit

private func tables(_ markdown: String) -> [RenderedTable] {
    RenderedMarkdown(markdown: markdown).content.runs.compactMap { $0[RenderedTableAttribute.self] }
}

private func text(_ cells: [AttributedString]) -> [String] {
    cells.map { String($0.characters) }
}

@Test func aTableIsOneCharacterWithItsRowsAndAlignment() throws {
    let markdown = """
    Before

    | Name | Count | Note | Plain |
    | :--- | ---: | :---: | --- |
    | Ada | 1 | first | a |
    | Bo | 22 | second | b |

    ## After
    """
    let rendered = RenderedMarkdown(markdown: markdown)
    #expect(rendered.plainText == "Before\n\n\u{FFFC}\n\nAfter")
    #expect(rendered.outline.first?.utf16Location == 11)
    let table = try #require(tables(markdown).first)
    #expect(table.columns == [.left, .right, .center, .natural])
    #expect(text(table.header) == ["Name", "Count", "Note", "Plain"])
    #expect(table.rows.map(text) == [["Ada", "1", "first", "a"], ["Bo", "22", "second", "b"]])
    let quote = "| Name | Count | Note | Plain |\n| :--- | ---: | :---: | --- |\n"
        + "| Ada | 1 | first | a |\n| Bo | 22 | second | b |"
    #expect(table.markdown == quote)
    #expect(tables(table.markdown) == [table])
}

@Test func cellsKeepInlineFormatting() throws {
    let table = try #require(tables("""
    | A | B | C | D |
    | --- | --- | --- | --- |
    | **bold** | *italic* | `code` | [link](https://example.com) and [local](a.md) |
    """).first)
    func style(_ column: Int) -> MarkdownPresentation? {
        table.rows[0][column].runs.first?[MarkdownPresentationAttribute.self]
    }
    #expect(style(0)?.strong == true)
    #expect(style(1)?.emphasis == true)
    #expect(style(2)?.monospaced == true)
    #expect(style(2)?.background == DocumentTheme.standard.codeBackground)
    let links = table.rows[0][3].runs.compactMap(\.link)
    #expect(links == [URL(string: "https://example.com")!])
    #expect(table.header[0].runs.first?[MarkdownPresentationAttribute.self]?.strong == true)
}

/// Empty, missing, extra, and piped cells. None of them moves another cell to a different column.
@Test func unevenRowsStayInTheirColumns() throws {
    let table = try #require(tables("""
    | A | B | C |
    | --- | --- | --- |
    | 1 || 3 |
    | 1 |
    | 1 | 2 | 3 | 4 |
    | a \\| b | | c |
    """).first)
    #expect(table.rows.map(text) == [["1", "", "3"], ["1", "", ""], ["1", "2", "3"], ["a | b", "", "c"]])
    #expect(table.markdown.contains("a \\| b"))
}

@Test func aQuotedTableHasOneBarAndNoneInItsCells() throws {
    let rendered = RenderedMarkdown(markdown: "> | A | B |\n> | --- | --- |\n> | 1 | 2 |")
    #expect(rendered.plainText == "│ \u{FFFC}")
    let table = try #require(rendered.content.runs.compactMap { $0[RenderedTableAttribute.self] }.first)
    #expect(text(table.rows[0]) == ["1", "2"])
}

@Test func theSampleDocumentHasItsTablesAndHeadings() throws {
    let url = try #require(Bundle.module.url(forResource: "Tables", withExtension: "md", subdirectory: "Fixtures"))
    let markdown = try String(contentsOf: url, encoding: .utf8)
    #expect(tables(markdown).map(\.columns.count) == [3, 3, 7])
    let rendered = RenderedMarkdown(markdown: markdown)
    #expect(rendered.outline.map(\.title) == ["Tables", "Small", "Alignment", "Wide", "After the Tables"])
    for heading in rendered.outline {
        let units = Array(rendered.plainText.utf16)[heading.utf16Location..<heading.utf16Location + heading.utf16Length]
        #expect(String(decoding: units, as: UTF16.self) == heading.title)
    }
}

@Test func columnsKeepTheirWidthWrapAtTheMaximumAndShareWhatIsLeft() {
    func widths(_ natural: [CGFloat], _ available: CGFloat) -> [CGFloat] {
        TableGeometry.columnWidths(natural: natural, available: available, maximum: 200)
    }
    // Fits. The table is as wide as its text.
    #expect(widths([50, 80], 400) == [50, 80])
    // One long column takes the room that is left, but not more than it needs.
    #expect(widths([50, 900], 400) == [50, 350])
    #expect(widths([50, 220], 400) == [50, 220])
    // Two long columns share it, and what the first does not need goes to the second.
    #expect(widths([900, 900], 500) == [250, 250])
    #expect(widths([210, 900], 500) == [210, 290])
    // Too wide for the page. Nothing is squeezed, so the table scrolls.
    #expect(widths([150, 900, 150, 900], 400) == [150, 200, 150, 200])
    // A narrow page with large text. A column is never wider than the page.
    #expect(widths([900, 100], 120) == [120, 100])
}

@Test func geometryPlacesCellsAndFindsTheRowsOnScreen() {
    let geometry = TableGeometry(columnWidths: [50, 100], rowHeights: [20, 40, 30, 10])
    #expect(geometry.size == CGSize(width: 150, height: 100))
    #expect(geometry.cellFrame(row: 2, column: 1) == CGRect(x: 50, y: 60, width: 100, height: 30))
    #expect(geometry.rowFrame(1) == CGRect(x: 0, y: 20, width: 150, height: 40))
    #expect(geometry.rows(from: -50, to: 500) == 0..<4)
    #expect(geometry.rows(from: 0, to: 20) == 0..<1)
    #expect(geometry.rows(from: 19, to: 21) == 0..<2)
    #expect(geometry.rows(from: 60, to: 95) == 2..<4)
    #expect(geometry.rows(from: 100, to: 200).isEmpty)
    #expect(geometry.rows(from: -20, to: 0).isEmpty)
}
