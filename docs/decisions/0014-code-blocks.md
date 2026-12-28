# 0014. Code blocks

Accepted for syntax highlighting and horizontal scrolling. Supersedes the fenced-code wrapping in 0006. That record is not rewritten.

## Decision

A fenced code block is highlighted once, while `RenderedMarkdown` is built, and drawn as its own non-wrapping, horizontally scrolling view. The rest of the document still wraps and still scrolls vertically. An indented code block has no language tag, so it stays plain monospaced text in the theme's code color, and it uses the same non-wrapping view. Inline code is unchanged: it stays in the paragraph and wraps with the paragraph.

`CodeHighlighter` in FerryKit is a single pass over the source. It does not use a third-party highlighter. FerryKit's only dependency is still swift-markdown. The fence tag is the first word, compared case-insensitively, with a leading `.` or `language-` removed and a `{…}` info string ignored. Known tags and aliases:

- Swift: `swift`
- Dart: `dart`, `flutter`
- Kotlin: `kotlin`, `kt`, `kts`
- JavaScript: `javascript`, `js`, `jsx`, `node`
- TypeScript: `typescript`, `ts`, `tsx`
- Python: `python`, `py`, `python3`
- JSON: `json`, `jsonc`
- YAML: `yaml`, `yml`
- Shell: `shell`, `shellscript`, `bash`, `sh`, `zsh`
- HTML and XML: `html`, `xml`, `xhtml`, `svg`
- CSS: `css`
- Ruby: `ruby`, `rb`
- Go: `go`, `golang`
- Rust: `rust`, `rs`
- C: `c`, `h`
- C++: `c++`, `cpp`, `cc`, `cxx`, `hpp`, `hh`, `hxx`
- Objective-C: `objc`, `objective-c`, `objectivec`, `m`, `mm`
- Java: `java`
- Markdown: `markdown`, `md`
- Diff: `diff`, `patch`

A missing tag, a blank tag, or an unknown tag (including `mermaid`) produces no tokens. The text is the theme's plain code color.

Tokens cover the source in UTF-16 ranges. The kinds are keyword, type, string, number, comment, attribute (including annotations), punctuation, and plain. A diff classifies `diff`/`index`/`---`/`+++` file headers, `@@` hunk headers, added lines, and removed lines. Anything the scanner does not claim is plain.

Each `DocumentTheme` carries a `CodeSyntaxPalette`. Plain text uses that theme's code color: Paper and Sepia ink, Night ink, Gridglow `#FFA652`, Automatic `.label`. The other kinds are chosen to read at WCAG AA 4.5:1 or better against that theme's existing code background. Paper, Sepia, Night, and Gridglow use the same channels in light and dark. Automatic uses a light and a dark pair for every kind other than plain, and plain follows the label, so it follows appearance. Gridglow's keywords, strings, numbers, and diff lines are neon on `#121C34`. The code background colors from 0007 are unchanged.

The rendered string stores the block as one U+FFFC object-replacement character, with a `RenderedCodeBlock` (source, language, caption, tokens) on `RenderedCodeBlockAttribute`. A known language captions its title. An unknown tag captions the raw tag. A missing tag has no caption. The character counts as one UTF-16 unit, so heading anchors and the reload scroll still name the same offsets. The following newline keeps the paragraph style, not the code background. Highlighting does not run again for a scroll, a layout pass, a rotation, or a width change. A theme change or a Dynamic Type change builds a new attributed string and applies the palette to the tokens already stored. It does not scan the source again.

The text view turns that character into a `CodeBlockAttachment`. The attachment's file type is `public.data`, because TextKit drops an undeclared identifier and then will not host a view. The file contents are one zero byte, never the document text. `NSTextAttachmentViewProvider` hosts a container: an optional one-line caption in the comment color, then a horizontal `UIScrollView` whose child is a non-scrolling, selectable `UITextView`. The text container's line break mode is clipping, and its width is the longest line, so a long line stays one line and the block scrolls sideways. The attachment is as wide as the line fragment the document offers, and its height is the inset plus the caption line plus the code line height times the line count. Width changes, including rotation and a split view, come from that proposed fragment. No timer, display link, or polling is involved.

A vertical drag on a block does not begin the block's pan unless the horizontal velocity is greater, and the block does not scroll vertically. The document keeps that drag. The code text view's own pan is off.

Copy inside a block is the selected source and uses `localOnly`. Share is removed there, and drag-out is off. The document's extra `SelectionMenuAction` items stay on the document text view and are not offered inside a block. A document selection that includes the attachment character, including Select All, copies the block's whole source in place of the placeholder. A selection cannot start in the surrounding text and end in the middle of a block, because the block is one character in the document. A block inside a quote keeps one quote bar beside the attachment, not one bar per source line.

Nothing in this path writes the document, and the source is not logged.

## Why

Character wrapping kept one selection, and it also made a long line unreadable. A second text view inside the attachment is what scrolls sideways without wrapping the document, and what still lets the reader select and copy the code. Classifying tokens at parse time is what keeps highlighting off the scroll and layout path. One UTF-16 character is what keeps the heading offsets from 0006 and 0012 honest after the block stops being the source text itself.
