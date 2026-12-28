# 0015. Mermaid diagrams, and how a block's view is hosted

Accepted. Supersedes three parts of 0014: who answers for a block's size, how its height is computed, and that a `mermaid` fence is a plain code block. Also supersedes 0012 on how a heading's position is measured. Those records are not rewritten.

## Decision

### Hosting a block

A block's size comes from its `NSTextAttachmentViewProvider`, with `tracksTextAttachmentViewBounds` on. The attachment does not override `attachmentBounds(for:attributes:location:textContainer:proposedLineFragment:position:)`. When it does, TextKit 2 reserves the space, treats the attachment as an image, and never calls `loadView`. 0014 overrode it, so every code block was blank. Its nil `image(for:...)` overrides hid the fallback file icon and are gone too. `HostedBlockAttachment` holds this for code and for diagrams.

A code line is the font's line height plus its leading. Without the leading a long block lost its last lines.

A heading's position is measured after everything above it is laid out. TextKit 2 estimates what it has not laid out, and a tall block makes that estimate wrong by hundreds of points. The line at the top of the screen is now looked up at the scroll offset. It was looked up at the top of the document, so a theme change or a reload in the middle went back to the top.

### Drawing a diagram

A fence tagged `mermaid`, in any case, is drawn. FerryKit marks the block (`RenderedCodeBlock.isMermaid`) and maps the theme (`MermaidThemeVariables`). The viewer does the rest. The block is still one UTF-16 character, and a copy still contributes its source.

`mermaid.min.js` 12.4.1 is an app resource, byte for byte from the npm package (SHA-256 `9b5293fd4b93ee841010d1089147c585d2a29a7f9605070d2a0d8d3c32f90820`). It is not a Swift package, and swift-markdown is still FerryKit's only dependency.

`MermaidRenderer` runs it in a `WKWebView` that is never on screen. Parsing and layout happen in WebKit's process. The finished SVG becomes one page of PDF with `WKWebView.pdf(configuration:)`, and that page is what the app keeps and draws. It is vector, so one drawing serves the preview and any zoom. `securityLevel` is `strict`.

`DiagramStore` belongs to one open document. It draws each source once for each set of colors, in document order. Scrolling, rotation, and text size reuse the drawing. The web view is made when something is waiting and released when nothing is. A drawing the document no longer uses is dropped. A source that has not finished after 20 seconds counts as failed and its page is thrown away. That limit is a one-shot sleep that exists only while a diagram is being drawn.

The block is 120 points tall until its diagram is drawn. Then it is the diagram's own shape, fitted to the column and never enlarged, under the hint "Tap to zoom". When that changes the height of something above the reader, the heading they jumped to, or the line at the top of the screen, stays where it was. The preview is rasterized off the main thread, once per width.

A source mermaid rejects is shown as a code block captioned "Diagram could not be rendered". Mermaid's own message is not shown or logged, because it quotes the source.

A tap opens the diagram in a full-screen cover: a `UIScrollView` over a tiled layer that draws the PDF page at the current zoom, off the main thread. It opens fitted and centered. Pinch and drag work as they do in Photos, a double-tap zooms in or back out, and an xmark closes it. It covers itself while the scene is not active, like the document (0008).

### Colors

The canvas is the theme's code background, nodes are the page color, and text is the theme's text. Lines are the heading glow where a theme has one, which makes Gridglow's neon cyan, and secondary text elsewhere. Charts and branches use the code token colors. Colors are flattened to opaque before mermaid sees them. Automatic is drawn again when the appearance changes. The other themes are the same in both, so a document keeps the look it opened with (0013).

### Privacy

The page cannot reach the network. A content rule list blocks every load, its Content-Security-Policy allows none, and any navigation after the first is refused. If the rules cannot be compiled, nothing is drawn. The data store is not persistent, and the source, the SVG, and the PDF are never written. WebKit does save the compiled rule list in the app's Library folder. It holds only the rule that blocks everything.

### Debug launch arguments

`-MFOpenFixture`, `-MFTheme`, `-MFScrollToHeading`, `-MFOpenDiagram`, and `-MFDiagramZoom` put a Debug build in a known place for screenshots. They are compiled out of Release. The theme is laid over the saved one for that process and is not saved. History records nothing.

## Why

MarkEdit, through its MarkEdit-preview extension (both MIT), showed that the bundled script in WebKit is the way to draw mermaid well, and that layout belongs in a container apart from the zoomed one. This is written from that idea. None of its code is here.

A live web view per diagram was the closer copy. It would keep a process alive for every diagram on the page, and WebKit's own double-tap is unreliable on a bare SVG. A PDF page keeps the sharpness, lets the web view go, and gives the zoom to `UIScrollView`.
