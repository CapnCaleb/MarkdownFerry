# 0028. Tables

Accepted for step 21. Supersedes this part of 0006, which is not rewritten: "Tables are rows of cells joined by ` | `, with the header row strong."

## Decision

A table is one character in the document, as a code block is (0014). `RenderedMarkdown` turns the markdown into a `RenderedTable`: the header, the rows, each column's alignment, and the inline formatting of each cell. `TableGeometry` works out where the cells go. Both are in FerryKit and are tested without a screen.

### In the document

- A column is as wide as its widest cell, up to 240 points at the default text size, and never wider than the page. Longer text wraps. Columns that wrap share any space that is left.
- A table wider than the page scrolls sideways by itself.
- The header row is strong, in the heading color, on the code background. Rules use each theme's table-rule color.
- Links open. Bold, italic, strikethrough, and code are drawn as in prose.
- Only the rows near the screen have views, so a long table does not slow the reader down.

### Full screen

The button above the table's trailing corner opens it. The cover and the scroll view are the ones diagrams use (0015), now shared in `ZoomView`. It scrolls both ways and pinches, and the text is drawn again at the new size, so it stays sharp.

### Selection and Clip

Each cell is a text view, so its text can be selected and clipped, in the document and full screen. A selection in the prose that runs across a table quotes the table's markdown.

### VoiceOver

The table is a data table. A cell is announced with its column header, and with its first cell as the row header. Each cell has a Clip action, because selecting text with VoiceOver is slow.

## Why

A table that is squeezed into a phone's width breaks words into columns of letters. Scrolling sideways is what the reader already does for code.

A web view would be a second text system in the reader, with its own selection, menus, and themes.

## Limits

- A selection stays inside one cell. To clip several, select across the whole table from the text around it, or clip them one at a time.
- Double-tap in the full-screen table selects a word. In a diagram it zooms.
- Markdown has no row headers. The first column is used, which is wrong for a table that does not start with names.
- Merged cells (`||` and `^^`) are not GitHub's syntax. Each cell keeps its own column.
- The header row does not stay in place while a long table scrolls.
- VoiceOver was checked by tests of what it is given, not by ear.
