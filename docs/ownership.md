# Ownership

Each file has one owner and one job. Change a file only to do that job.

## App icons

| File | Job |
| --- | --- |
| `MarkdownFerry.icon` | The viewer's icon, in every appearance. Edit it in Icon Composer. See `docs/decisions/0023-app-icon.md`. |
| `MarkdownFerryServer.icon` | The menu bar app's icon, in every appearance. Edit it in Icon Composer. See `docs/decisions/0024-server-app-icon.md`. |

## MarkdownFerry (iOS/iPadOS viewer)

| File | Job |
| --- | --- |
| `MarkdownFerry/MarkdownFerryApp.swift` | Viewer scenes: the root window, and one window per opened document. External events go to the root. Links FerryKit. The shared URL cache does not write to disk. |
| `MarkdownFerry/ViewerRootView.swift` | The viewer's root: History and Macs, the file picker, Open In, and the in-app document cover. |
| `MarkdownFerry/DocumentOpener.swift` | Chooses a new window or this scene for an open, and holds the document shown in this scene. |
| `MarkdownFerry/ViewerSession.swift` | Browse, pairing, the names of paired Macs, per-Mac libraries, history recording, and the in-memory maps of open documents and their reviews, including a local file's text. An in-app document is dropped from the maps when it is closed. |
| `MarkdownFerry/ViewerDeviceName.swift` | The name this install sends in hello. |
| `MarkdownFerry/ViewerLayout.swift` | Spacing shared by the viewer screens. |
| `MarkdownFerry/HistoryModel.swift` | Screen model for history: the filter, this device's section name, and the store. |
| `MarkdownFerry/HistoryView.swift` | History list, the filter, clear, and the plus button. |
| `MarkdownFerry/MacBrowserView.swift` | Macs on the network, paired Macs that are away, and the selected Mac's library. |
| `MarkdownFerry/MacLibraryModel.swift` | Screen model for one Mac: connect, passcode and whether it is complete, a pairing the Mac no longer has, document list, unpair. |
| `MarkdownFerry/MacLibraryView.swift` | One Mac's documents, passcode prompt, the unreachable state and Try Again, and unpair. |
| `MarkdownFerry/DocumentRowLabel.swift` | One row of that list: name, date or relative time, and subfolder. |
| `MarkdownFerry/PasscodeEntryView.swift` | The six-digit code the Mac is showing, why it is asked for, and Pair in the navigation bar. |
| `MarkdownFerry/DocumentWindowID.swift` | Window identifier. It is not the document text. |
| `MarkdownFerry/DocumentWindowModel.swift` | Screen model for one document window: fetch, a file already in memory, its review, reload offer, the gone state, and the theme captured at open. |
| `MarkdownFerry/DocumentWindowView.swift` | One document's chrome, in a window or filling the scene: title, Review and its count, the clip confirmation, theme, reload, close when it fills the scene, the gone state, the app-switcher cover, and the trailing toolbar priorities. |
| `MarkdownFerry/ReviewModel.swift` | Screen model for one window's review: clips, notes, order, and sending it to the Mac. |
| `MarkdownFerry/ReviewView.swift` | The review sheet: items, notes, edit mode, discard, send, and its own app-switcher cover. |
| `MarkdownFerry/SharedReview.swift` | A local document's review as in-memory markdown for the share sheet. |
| `MarkdownFerry/ReadingThemePreference.swift` | Device-local last reading theme. UserDefaults stores the identifier only. |
| `MarkdownFerry/DocumentTextView.swift` | Document body: rendered markdown, the heading list, scroll to top, and jump requests. |
| `MarkdownFerry/ReadOnlyDocumentText.swift` | Read-only TextKit 2 text view, theme drawing, the top content inset, scroll placement, swapping in finished diagrams, and turning a selection into quotes. No Copy, Share, or drag-out. |
| `MarkdownFerry/SelectionMenu.swift` | The selection menu in prose and code: Clip first, the system's suggestions, no Copy or Share. |
| `MarkdownFerry/CodeBlockAttachment.swift` | How the text view hosts and sizes any block, and one code block as a non-wrapping, horizontally scrolling text view. Highlight colors are applied when the attachment is created. |
| `MarkdownFerry/DiagramAttachment.swift` | One mermaid fence in the document: placeholder, fitted preview, or its source when it cannot be drawn. |
| `MarkdownFerry/DiagramStore.swift` | One open document's drawings, in memory. Draws each source once per set of colors and releases the web view when idle. |
| `MarkdownFerry/MermaidRenderer.swift` | Runs the bundled mermaid.js in an off-screen web view with no network, and turns the result into a vector page. |
| `MarkdownFerry/DiagramZoomView.swift` | One diagram full screen, in the shared zoom cover. |
| `MarkdownFerry/ZoomView.swift` | The full-screen cover and the pinching, two-way scroll view that diagrams and tables share. |
| `MarkdownFerry/TableAttachment.swift` | One table in the document: its size, sideways scrolling, and the button that opens it full screen. |
| `MarkdownFerry/TableGridView.swift` | Draws a table's cells and rules, with a text view for each cell near the screen, Clip, links, and what VoiceOver reads. |
| `MarkdownFerry/TableZoomView.swift` | One table full screen, with Clip. |
| `MarkdownFerry/Mermaid/` | mermaid.min.js 13.0.0, unmodified, without the ELK layout engine, and its license. |
| `MarkdownFerry/DebugLaunchFixture.swift` | Debug builds only. Launch arguments that open a file in the reader with a theme, a heading, and a diagram, for screenshots, and that list a server at a loopback port. |
| `MarkdownFerry/Assets.xcassets` | Viewer asset catalog: the accent color, and pictures of the icon for the empty Mac screens. |

## MarkdownFerryServer (macOS menu bar)

| File | Job |
| --- | --- |
| `MarkdownFerryServer/MarkdownFerryServerApp.swift` | Menu bar ferry and its window, hidden Dock icon, and the server window scene. |
| `MarkdownFerryServer/ServerWindowView.swift` | Server window: vended files, watched folders, received reviews, trusted devices, Quit, and the drop target. Renders no markdown. |
| `MarkdownFerryServer/QuitButton.swift` | Quit MarkdownFerry and its Command-Q, for the window, the panel, and the app menu. |
| `MarkdownFerryServer/ServerWarning.swift` | The warning box the Reviews and Pairing sections share. |
| `MarkdownFerryServer/ServerDocumentsView.swift` | Vended-file list, remove controls, and the import button. |
| `MarkdownFerryServer/ServerDevicesView.swift` | Current passcode and the trusted-device list with unpair, or why the pairing keys cannot be read, with Try Again and Reset Pairing. Shows a hello name when it has one. |
| `MarkdownFerryServer/ServerDocuments.swift` | Screen model for the vended-file list. Bookmarks stay in memory. |
| `MarkdownFerryServer/ServerFolders.swift` | Screen model for the watched folders: watch, stop, reveal, and remembering them. |
| `MarkdownFerryServer/ServerFoldersView.swift` | Watched-folder rows and the Watch Folder button. |
| `MarkdownFerryServer/WatchedFolderStore.swift` | Folder ids and bookmarks in UserDefaults. No file names. |
| `MarkdownFerryServer/ServerDrop.swift` | Sorts a drop on the window into files to vend and folders to watch. |
| `MarkdownFerryServer/ServerDevices.swift` | Screen model for the passcode and trusted devices, named from hello: reading the pairing keys, retrying, and resetting them. |
| `MarkdownFerryServer/ServerReviews.swift` | Screen model for the reviews received since launch, turning one away when there is no folder, and the file a row drags out. |
| `MarkdownFerryServer/ServerReviewsFolder.swift` | Screen model for the reviews folder: choosing, finding, and remembering it. |
| `MarkdownFerryServer/ReviewsFolderStore.swift` | The reviews folder's bookmark, name, and path in UserDefaults. |
| `MarkdownFerryServer/ReviewsFolderPanel.swift` | The open panel that picks it. |
| `MarkdownFerryServer/ServerReviewsView.swift` | The reviews folder or its warning, received-review rows, drag-out, and the save, reveal, and remove menu. |
| `MarkdownFerryServer/ReviewArrivalNotice.swift` | The quiet notifications for a received review and for one with no folder to go in. |
| `MarkdownFerryServer/DebugServerFixture.swift` | Debug builds only. A vended document, drops and stops from a named pasteboard, made-up pairing keys that can refuse and can outlast a launch, a given install id, a covered passcode, and a picture of the window, from launch arguments. The unit tests' host uses in-memory keys. |
| `MarkdownFerryServer/ServerSession.swift` | Pairing, Bonjour, advertising again when the Mac wakes, document sessions, handing a received review to its model, and shutting all of it down on quit. Admitted connections stay open. A handshake does not keep the session alive. |
| `MarkdownFerryServer/InstallIDStore.swift` | The id this Mac keeps through Reset Pairing, in UserDefaults. |
| `MarkdownFerryServer/VendedFileRules.swift` | Which files can be vended, and how a row names them. |
| `MarkdownFerryServer/Assets.xcassets` | Server asset catalog: the accent color, and the menu bar ferry. |
| `MarkdownFerryServerTests/ServerModelTests.swift` | Lifetime tests for the documents model and the session, file-kind checks, and the in-memory key store. |
| `MarkdownFerryServerTests/ServerDevicesTests.swift` | Refused keys, trying again, resetting, unpairing, shutting down, and the model's lifetime. |
| `MarkdownFerryServerTests/ServerFoldersTests.swift` | Watching, relaunch, unavailable folders, a mixed drop on the real window, and the model's lifetime. |
| `MarkdownFerryServerTests/ServerReviewsTests.swift` | Receiving, saving, copying, removing, and dragging a review, and the model's lifetime. |
| `MarkdownFerryServerTests/ServerReviewsFolderTests.swift` | No folder, remembering, following a move, a folder that is gone, and the model's lifetime. |

## MarkdownFerryTests

| File | Job |
| --- | --- |
| `MarkdownFerryTests/ViewerModelTests.swift` | Lifetime tests for the viewer screen models, the in-memory window rules, local files, per-window themes, history, and which scene an open uses. |
| `MarkdownFerryTests/SelectionMenuTests.swift` | Clip in prose and code, no Copy, and the quotes a selection becomes. |
| `MarkdownFerryTests/ReviewModelTests.swift` | Review items, notes, order, delivery, failure, and the model's lifetime. |
| `MarkdownFerryTests/HostedReader.swift` | Puts the reader in an iPhone-sized window for the layout tests. |
| `MarkdownFerryTests/DiagramTests.swift` | Diagrams drawn once, the fallback, sources that ask for ELK, each diagram type from the one file, colors, no network, release, reading position, and zoom. |
| `MarkdownFerryTests/CodeBlockLayoutTests.swift` | A long code line stays one line, and the reader hosts each block at its full height with the text below it. |
| `MarkdownFerryTests/TableTests.swift` | A hosted table's size and scrolling, rows near the screen, selection and Clip, VoiceOver headers, and full screen. |
| `MarkdownFerryTests/PasscodeEntryTests.swift` | One Pair button, in the navigation bar, dimmed until the code is complete. |

## FerryKit

| File | Job |
| --- | --- |
| `FerryKit/Package.swift` | Local package manifest. swift-markdown is the one dependency. |
| `FerryKit/Sources/FerryKit/FerryKit.swift` | Shared library shell. |
| `FerryKit/Sources/FerryKit/FerryProtocol.swift` | Protocol version this build speaks. |
| `FerryKit/Sources/FerryKit/FerryProtocolError.swift` | Thrown errors at the protocol boundary. |
| `FerryKit/Sources/FerryKit/FerryFrame.swift` | Length-prefix header and the maximum payload size. |
| `FerryKit/Sources/FerryKit/LengthPrefixFramer.swift` | `NWProtocolFramer` that splits and joins frames. |
| `FerryKit/Sources/FerryKit/FerryTransport.swift` | Inserts the framer above a caller-supplied parameter stack. |
| `FerryKit/Sources/FerryKit/DocumentIdentity.swift` | Server-assigned document id and SHA-256 content hash. |
| `FerryKit/Sources/FerryKit/DocumentOrigin.swift` | Watched-folder id, and whether a document was dropped or found in a folder. |
| `FerryKit/Sources/FerryKit/DocumentSection.swift` | Groups and sorts a Mac's listings for the viewer. |
| `FerryKit/Sources/FerryKit/FerryMessage.swift` | Message types and their Codable fields. |
| `FerryKit/Sources/FerryKit/FerryMessageCodec.swift` | Encodes and decodes one message payload. |
| `FerryKit/Sources/FerryKit/FerryConnection.swift` | Sends and receives typed messages on an `NWConnection`. |
| `FerryKit/Sources/FerryKit/FerryService.swift` | Bonjour service type, instance-name limit, and the TXT record: device id, install id, and run. |
| `FerryKit/Sources/FerryKit/FerryDeviceID.swift` | Stable id of one install, and its TLS identity. |
| `FerryKit/Sources/FerryKit/FerryDeviceName.swift` | Trims the device name hello carries. |
| `FerryKit/Sources/FerryKit/PairingKeyStore.swift` | Keychain protocol and the generic-password store: the data-protection keychain on iOS, the login keychain on macOS. Logs a refused request's status, and says whether a person denied it. |
| `FerryKit/Sources/FerryKit/PairingTranscript.swift` | Bytes of one passcode pairing exchange. |
| `FerryKit/Sources/FerryKit/FerryPairing.swift` | Passcode, TLS pre-shared keys without session resumption, telling a refused key from a Mac that is not there, trust, device name, install id, unpair, and reset. |
| `FerryKit/Sources/FerryKit/FerryAdvertiser.swift` | Advertises the Mac and accepts connections. Cancels the listener when released. |
| `FerryKit/Sources/FerryKit/FerryBrowser.swift` | Browses for Macs, reads their TXT records, and says when the list changes. Cancels the browser when released. |
| `FerryKit/Sources/FerryKit/KnownMac.swift` | The Mac list: Macs on the network, paired ones that are away, and one whose pairing was reset. |
| `FerryKit/Sources/FerryKit/VendedFileSource.swift` | Read and watch seams for one vended file. |
| `FerryKit/Sources/FerryKit/VendedDocumentRegistry.swift` | In-memory vended-document list, fresh reads, and added, changed, and removed events. |
| `FerryKit/Sources/FerryKit/DocumentTheme.swift` | Reading themes: semantic and fixed colors, code token colors, Dynamic Type text styles, and the theme identifier. |
| `FerryKit/Sources/FerryKit/CodeSyntax.swift` | Fence-language aliases, the mermaid mark, and the one-pass code tokenizer. |
| `FerryKit/Sources/FerryKit/MermaidThemeVariables.swift` | A reading theme's colors under mermaid's variable names. |
| `FerryKit/Sources/FerryKit/MarkdownOutline.swift` | Heading anchors and the reading place matched against an outline. |
| `FerryKit/Sources/FerryKit/ReadingScroll.swift` | Content offset that places a heading, or the top of the document, just below the top inset. |
| `FerryKit/Sources/FerryKit/MarkdownPresentation.swift` | Per-run style attribute the viewer turns into a system font, color, and optional heading shadow. |
| `FerryKit/Sources/FerryKit/RenderedMarkdown.swift` | Parses markdown into an attributed string, one character per code block or table, and a heading outline. |
| `FerryKit/Sources/FerryKit/RenderedTable.swift` | A parsed table: its cells, column alignment, and markdown. |
| `FerryKit/Sources/FerryKit/TableGeometry.swift` | Column widths, and where each cell of a table goes. |
| `FerryKit/Sources/FerryKit/SecurityScopedFileSource.swift` | macOS bookmark, fresh read, and file-system watch for one vended file. |
| `FerryKit/Sources/FerryKit/FolderBookmark.swift` | macOS bookmark of a folder, read-only for a watched one and read-write for the reviews folder, and the sandbox access it opens. It can be saved. |
| `FerryKit/Sources/FerryKit/FolderScanner.swift` | macOS folder naming, the recursive markdown scan, and reading one watched file. Writes nothing. |
| `FerryKit/Sources/FerryKit/FolderEventStream.swift` | macOS FSEvents stream, and which events matter. |
| `FerryKit/Sources/FerryKit/FolderWatcher.swift` | macOS debounced scans of one folder, its sandbox access, and following a move. |
| `FerryKit/Sources/FerryKit/FolderVendor.swift` | macOS: keeps the registry in step with one watched folder. |
| `FerryKit/Sources/FerryKit/LocalMarkdownFile.swift` | One-shot read of a markdown file into memory. No bookmark. An inbox copy is deleted. |
| `FerryKit/Sources/FerryKit/OpenHistory.swift` | Opened names: one row per computer and file name, newest first, and filtering. |
| `FerryKit/Sources/FerryKit/OpenHistoryStore.swift` | Reads and writes the history file. The file is names and dates only. |
| `FerryKit/Sources/FerryKit/FerryDocumentServer.swift` | Hello, list, fetch, received reviews, and added, changed, and removed notices on an admitted connection. Releasing it closes those connections. |
| `FerryKit/Sources/FerryKit/FerryDocumentClient.swift` | Viewer side of one admitted connection: hello, list, fetch, sending a review, and notices. Releasing it closes the connection. |
| `FerryKit/Sources/FerryKit/FerryMacLink.swift` | One viewer connection to one Mac: passcode or stored key, unreachable or refused, connecting again when the Mac is back, the document list, and a review sent with one silent reconnect. |
| `FerryKit/Sources/FerryKit/Review.swift` | A review, its items, and their quotes and ids. |
| `FerryKit/Sources/FerryKit/ReviewDraft.swift` | The review being written: add, note, move, remove, and what is left after a send. |
| `FerryKit/Sources/FerryKit/ReviewMarkdown.swift` | The review as markdown, and its file name. |
| `FerryKit/Sources/FerryKit/ReviewFolder.swift` | macOS. Saves a review in the chosen folder and copies it elsewhere without replacing a file. |
| `FerryKit/Tests/FerryKitTests/FerryKitTests.swift` | Proves the package tests run. |
| `FerryKit/Tests/FerryKitTests/MessageRoundTripTests.swift` | Message and header round trips. |
| `FerryKit/Tests/FerryKitTests/FramingTests.swift` | Split, coalesced, oversize, and malformed frames. |
| `FerryKit/Tests/FerryKitTests/LoopbackTests.swift` | In-process list and fetch. |
| `FerryKit/Tests/FerryKitTests/InProcessSupport.swift` | Loopback listener and raw socket helpers for the tests. |
| `FerryKit/Tests/FerryKitTests/MemoryPairingKeyStore.swift` | In-memory `PairingKeyStore` for tests. |
| `FerryKit/Tests/FerryKitTests/DiscoveryTests.swift` | Service name, TXT record, passcode shape, and device id. |
| `FerryKit/Tests/FerryKitTests/PairingTests.swift` | Passcode TLS, stored-key reconnect, device name, and unpair over loopback. |
| `FerryKit/Tests/FerryKitTests/MacLinkStateTests.swift` | Unreachable, refused, and unpaired, over loopback and Bonjour; connecting again; ids with a zero byte; and the Mac list. |
| `FerryKit/Tests/FerryKitTests/PairingStoreTests.swift` | Which keychain statuses count as denied, and reset. |
| `FerryKit/Tests/FerryKitTests/VendedDocumentTests.swift` | Fresh reads, change notices, bookmark watches, and a watched file that is released. |
| `FerryKit/Tests/FerryKitTests/FolderTests.swift` | Folder names, scans, which events matter, live watching, moves, deletion, and the watcher's lifetime. |
| `FerryKit/Tests/FerryKitTests/DocumentSectionTests.swift` | Sections, their order, and newest first. |
| `FerryKit/Tests/FerryKitTests/DocumentServerTests.swift` | List, fetch, notices, hello names, a connection that stays open after pairing, and a server released while it is serving. |
| `FerryKit/Tests/FerryKitTests/DocumentClientTests.swift` | Viewer list, fetch, notices, a trusted reconnect, and a client released while it is reading. |
| `FerryKit/Tests/FerryKitTests/ReviewTests.swift` | The draft, the markdown format, file names, and the reviews folder. |
| `FerryKit/Tests/FerryKitTests/ReviewDeliveryTests.swift` | A review over loopback: saved, refused, unpaired, an older peer, and a reconnect. |
| `FerryKit/Tests/FerryKitTests/MarkdownRenderingTests.swift` | Parsed markdown, the heading outline, code blocks, and reading-place matching. |
| `FerryKit/Tests/FerryKitTests/TableTests.swift` | Parsed cells, alignment and formatting, column widths, and which rows are near the screen. |
| `FerryKit/Tests/FerryKitTests/Fixtures/Tables.md` | Sample tables, for the tests and for screenshots with `-MFOpenFixture`. |
| `FerryKit/Tests/FerryKitTests/CodeSyntaxTests.swift` | Token kinds for each language, fence aliases, and the plain fallback. |
| `FerryKit/Tests/FerryKitTests/MermaidThemeTests.swift` | Each theme's diagram colors. |
| `FerryKit/Tests/FerryKitTests/ReadingScrollTests.swift` | Scroll offset for a heading and for the top, including the top and bottom clamps. |
| `FerryKit/Tests/FerryKitTests/ThemeContrastTests.swift` | Contrast of each reading theme, including code tokens, and that fixed themes do not follow appearance. |
| `FerryKit/Tests/FerryKitTests/LocalMarkdownFileTests.swift` | In-memory reads, rejected files, and inbox copies that are deleted. |
| `FerryKit/Tests/FerryKitTests/OpenHistoryTests.swift` | History order, dedupe, filtering, delete, and the file round trip. |
| `FerryKit/Tests/FerryKitTests/KeychainPairingKeyStoreTests.swift` | The shipping store on the real Mac login keychain, under a service made for the test. |
| `FerryKit/Tests/FerryKitTests/LifetimeTests.swift` | Lifetime tests for the browser, the advertiser, a started connection, and pairing. |

## Project

| File | Job |
| --- | --- |
| `MarkdownFerry.xcodeproj/project.xcproj` | App targets, the FerryKit dependency, and build settings. |
| `MarkdownFerry.xcodeproj/xcshareddata/xcschemes/MarkdownFerry.xcscheme` | Builds, tests, and runs the viewer. |
| `MarkdownFerry.xcodeproj/xcshareddata/xcschemes/MarkdownFerryServer.xcscheme` | Builds, tests, and runs the menu bar server. |
| `Config/MarkdownFerry-Info.plist` | Viewer local-network usage string, Bonjour service list, and document types for Open In. |
| `Config/MarkdownFerryServer-Info.plist` | Server local-network and Documents usage strings, and Bonjour service list. |
| `Config/MarkdownFerryServer.entitlements` | Sandbox network server and client, Downloads, and files and folders picked in a panel, for the menu bar app. No temporary exception. |

## Docs

| File | Job |
| --- | --- |
| `docs/PLAN.md` | Product plan and step list. |
| `docs/ownership.md` | This map. |
| `docs/decisions/0001-architecture.md` | Architecture decision. |
| `docs/decisions/0002-protocol.md` | Protocol, framing, and connection decision. |
| `docs/decisions/0003-discovery-and-pairing.md` | Bonjour, passcode TLS, and the long-term key. |
| `docs/decisions/0004-mac-server.md` | Menu bar server, in-memory bookmarks, and live document sessions. |
| `docs/decisions/0005-ios-browse-and-fetch.md` | Viewer browse, passcode, in-memory windows, and the hello name. |
| `docs/decisions/0006-renderer.md` | Markdown rendering, the text view, heading navigation, and `documentAdded`. |
| `docs/decisions/0007-themes.md` | Reading themes, the picker, and the last-selected identifier. |
| `docs/decisions/0008-privacy.md` | App-switcher cover, no export, local files read into memory, and the disk-write audit. |
| `docs/decisions/0009-finish.md` | Lifetime release, idle work, the notarization script, and the Instruments checklist. |
| `docs/decisions/0010-history.md` | History of opened names, the plus button, and the Application Support file. |
| `docs/decisions/0011-iphone-in-app-documents.md` | iPhone documents open in the scene. iPad documents stay in their own windows. |
| `docs/decisions/0012-reader-fixes.md` | Top inset, first-open theme, heading scroll, toolbar priority, and scroll to top. |
| `docs/decisions/0013-theme-captured-at-open.md` | A document copies the saved theme once, when it opens. |
| `docs/decisions/0014-code-blocks.md` | Syntax highlighting, token colors, and non-wrapping horizontally scrolling code blocks. |
| `docs/decisions/0015-mermaid-diagrams.md` | Mermaid diagrams, full-screen zoom, and how the text view hosts and sizes a block. |
| `docs/decisions/0016-mermaid-without-elk.md` | Which mermaid build is bundled, and why it has no ELK. |
| `docs/decisions/0017-mermaid-13.md` | Mermaid 13, and the rule that dependencies are permissively licensed. |
| `docs/decisions/0018-review-mode.md` | Clip instead of Copy, the review, where it goes, and its markdown format. |
| `docs/decisions/0019-review-message.md` | The review message, protocol version 2, and no TLS resumption. |
| `docs/decisions/0020-received-reviews.md` | The reviews folder, the Mac's list, and its entitlements. |
| `docs/decisions/0021-mac-login-keychain.md` | Why the Mac's pairing keys are in the login keychain, its signing team, and the keychain log. |
| `docs/decisions/0025-chosen-reviews-folder.md` | The chosen reviews folder, no sandbox exception, and what happens without one. |
| `docs/decisions/0026-quitting-and-keychain-refusals.md` | Quit, reading the pairing keys again after a refusal, and Reset Pairing. |
| `docs/decisions/0027-unreachable-is-not-unpaired.md` | Unreachable, refused, and unpaired; connecting again; the install id; and where Pair is. |
| `docs/decisions/0028-tables.md` | How tables are laid out, scrolled, opened full screen, and clipped. |
| `scripts/release-mac.sh` | Archives, notarizes, staples, and zips the Mac app. Team ID and notary profile come from the environment. |
| `README.md` | What the apps are, privacy, how to build and pair, the license, third-party notices, and the release checklist. |
| `CHANGELOG.md` | What changed in each release. |
| `LICENSE` | MIT license. Copyright holder Caleb. |
