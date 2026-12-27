# 0008. Privacy

Accepted for step 8.

## Decision

Each document scene reads its own `scenePhase`. While the phase is `.inactive` or `.background`, the window draws a full-screen cover in that window's theme page color and the navigation title is an empty string. The cover has no title and no text. The heading list is dismissed, so a sheet of headings is not left up. Becoming active removes the cover and shows the title again. The model stays in memory, so the text is still there. This uses the scene's `scenePhase` only. There is no `UIApplication` and no walk of the connected scenes. The Mac list is not a document window, so it is not covered. Screenshots of an active window are not blocked.

There is no `ShareLink`, no `fileExporter`, and no drag of the document. The text view's drag interaction is off, and its drag delegate returns no items. The edit menu for a non-empty selection is the system's suggested actions with the Share menu removed, then any later selection action. Copy, Look Up, and the other suggested actions stay. An empty selection still returns nil, which keeps the system menu. Copy writes the selected characters as UTF-8 plain text on the general pasteboard with `localOnly` and no expiration date. That is a normal local copy. It does not ride Universal Clipboard. The app does not create a named pasteboard.

The app does not create an `NSUserActivity`. Document windows handle no external events, so a file open is delivered to the main scene. The restored window value is still only the UUID from step 5.

Open File uses `fileImporter` for markdown and plain text, one file, and ignores a cancel. Open In is registered as a viewer of `net.daringfireball.markdown` and `public.plain-text`, alternate rank, with `LSSupportsOpeningDocumentsInPlace` off. A file URL that opens the app is handled by the main scene's `onOpenURL`. `LocalMarkdownFile` starts security-scoped access, reads the bytes with the uncached option, and stops that access before it returns. It does not make a bookmark and it does not copy the file. `.md`, `.markdown`, `.txt`, and `.text` are accepted by name. Anything else must be markdown or plain text, and source code is rejected. The text has to be UTF-8. The display name is the file name.

A URL inside the inbox directory passed by the caller is a copy the system made. That copy is deleted after the bytes are in memory, including when the read or the type check fails. The directory itself, and a sibling whose name only starts with the same letters, are not deleted. A picked file outside the inbox is left where it is. If the inbox copy cannot be removed, the open fails and the text is not kept. The viewer passes `Documents/Inbox`.

The text is stored on the window model and in the process's open-window map, so a window rebuilt in this process can show it again. The window id is still a UUID. After a relaunch the map is empty and the window shows the same gone state as a served document. The theme is captured at open. There is no channel, so a local file does not offer reload and does not show the removed overlay.

## Disk-write audit

- `URLCache.shared` is replaced at launch with a cache whose memory and disk capacities are both 0. The viewer does not load documents through `URLSession`. Links still open in Safari, which is outside this process.
- Nothing in the apps or FerryKit calls `print`, `Logger`, `os_log`, or `NSLog`. Thrown errors name the failure and do not include the markdown.
- No `@SceneStorage`, SwiftData, or file write of document text. UserDefaults still stores only the theme identifier. The Keychain still stores pairing keys and device names, not documents.
- The window's codable value is `DocumentWindowID`. Encoding it does not include the title or the text. `UITextView.interactionState` is selection, scroll position, and first responder, not the text. The app does not write that state.
- The Mac server's bookmarks stay in memory for the session, which is the step 4 design. The viewer does not use `SecurityScopedFileSource` and does not create a bookmark.
- Spell checking, autocorrection, and data detectors on the text view stay off. The view is not editable.
- The local read uses `Data(contentsOf:options:)` with `.uncached`. The only file the viewer deletes is an inbox copy. It does not write a temporary file.
- The pasteboard is touched only from Copy. The item is local-only plain text on the general pasteboard, with no expiration date and no second pasteboard.

No timer was added. The cover follows `scenePhase`. A file is read when the user opens it. Idle work is unchanged.

`LocalMarkdownFile` is tested for accepted types, a file left in place, an inbox copy deleted after a good read, a failed inbox read that still deletes, a lookalike path that is not deleted, and an empty file. The local window has a lifetime test. A restored id has no text, and the encoded window id and the theme default do not contain the document.

## Why

The text is still the privacy boundary from step 1. The app switcher takes its picture while the scene is inactive, so the cover has to be up for both inactive and background, and it has to be this scene's phase so one iPad window can be covered while another is in front. A window value that cannot hold the text is still what makes a relaunch show the gone state, for a served document and for a file opened on the device. Deleting an inbox copy, and only an inbox copy, is how Open In can hand the app a file without that file staying in the container. Copy stays because that was the decision, and `localOnly` is what keeps that copy from being a handoff.
