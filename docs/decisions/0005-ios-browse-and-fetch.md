# 0005. iOS browse and fetch

Accepted for step 5.

## Decision

The viewer browses with the existing `FerryBrowser` (peer-to-peer already on). The main window lists those Macs. Choosing one connects. A stored key connects with no passcode. No key, or a key the Mac rejects, asks for the six digits the Mac is showing. Pairing stores the long-term key the way step 3 already does. The window then lists that Mac's documents and updates the rows when `documentChanged` or `documentRemoved` arrives. There is no timer. A file the Mac starts vending after the list was fetched is not a notice in this protocol, so the list is requested again when the scene becomes active and when the reader pulls to refresh. Unpair deletes the key, closes that connection, and returns to the passcode field.

Opening a document calls `openWindow` on a `WindowGroup(for: DocumentWindowID)`. The value is a UUID. It is not the markdown, the title, or the Mac. The process keeps a map from that UUID to the Mac and the document id, in memory only. The new window fetches when it appears. Opening the same document again mints a new UUID, so it fetches again. The text lives on that window's model. Nothing in the viewer writes document text to a file, a cache, SwiftData, UserDefaults, or scene storage.

The system may restore a document window after a relaunch, because the window value is the UUID and restoration stays on. The map does not survive the relaunch, and the window does not fetch. It shows "This document is gone. Open it again from your Mac." Backgrounding does not drop the model, so the text is still there when the app comes back. Killing the app drops it.

A `documentChanged` notice for the open document does not replace the text and does not move the scroll position. The toolbar keeps a reload button laid out the whole time; it becomes visible when a new hash arrives. Reloading fetches and then replaces the text. `documentRemoved` leaves the text in place and shows a small overlay that the Mac no longer has the file.

The document body is drawn by `DocumentTextView`, a scrolling read-only `Text`. Step 6 replaces that view. The window model and the chrome stay.

Hello now carries a device name, still at protocol version 1, because nothing has shipped and both apps move together. The name is required on the wire. Empty means the Mac keeps showing the id. The viewer sends `UIDevice.current.name`, fitted to 64 characters, or "iPhone" / "iPad" when that name is blank. `Host` is not available on iOS. The Mac stores the fitted name in the pairing keychain under `name.<device id>` and shows it in the trusted-device list. Unpair deletes the name with the key. Until a hello arrives, the row is the id.

`FerryDocumentClient` and `FerryMacLink` own the viewer side of a connection. The app's screen models are `ViewerSession`, `MacLibraryModel`, and `DocumentWindowModel`. Each has a lifetime test. The iPhone scene manifest allows multiple scenes so a document can open in a new window there too.

## Why

The document text is the privacy boundary from step 1. A window value that cannot hold the text means a system restore has nothing to put back, and a force-quit still forgets the document. Fetching on every open, instead of reusing a window, is how a reopen sees an edit the Mac made. A change notice that only reveals a reload control is how the reader keeps their place.

The trusted-device list was an id because hello had no name. The name belongs in hello, not in a second request, and in the keychain beside the key so the list is still readable after the Mac relaunches. The keychain item is not document content.

The client lives in FerryKit so the list, fetch, and notice demux are tested on a loopback socket. The views stay a list, a passcode field, and a text scroller.
