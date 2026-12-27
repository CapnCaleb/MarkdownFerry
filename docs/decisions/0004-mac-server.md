# 0004. Mac server

Accepted for step 4.

## Decision

The Mac app is a server. It vends files and does not render Markdown.

The menu bar item is a `MenuBarExtra` with the `.window` style. The Dock icon stays hidden (`LSUIElement`). A drop cannot land on the status icon with public API. `MenuBarExtra` does not hand out the `NSStatusItem`. `NSStatusBarButton` has no drag-destination method. The older `statusItem.view` path is not what `MenuBarExtra` uses, and searching the status-bar windows for the item would be private. The drop target is the menu bar window, which opens on one click, and the ordinary `Window`, which is presented at launch. Both show the same window view, so a drag from Finder can land on the window that is already open. Add File is the fallback. The app activates itself before that panel because a menu bar process is not already the active app.

There is no document limit. Each row shows the file name and a location hint (the parent folder, with the home directory written as `~`) and a remove control. A file is kept as a security-scoped bookmark, plus a bookmark of its parent directory, both in memory for this session. The list is not written anywhere. Quitting forgets it. The file's text is never copied into the app. Every list and every fetch reads the file from disk, so an edit on the Mac is served without importing again. The text has to be UTF-8. If a list-time read fails, the last hash stays, so a file in the middle of a save does not vanish. A fetch that cannot be read is `error.notFound`. A document that does not fit in one frame is `error.frameTooLarge`, and the connection stays open.

A vended file is watched with `DispatchSource` on an `O_EVTONLY` descriptor: the file for in-place writes, and the parent directory so an atomic save (write aside, then rename into place) is noticed. Delete and rename rearm the file descriptor, because that save replaces the inode. Nothing polls. A `documentChanged` notice goes out only when a fresh read has a new SHA-256. Removing a row sends `documentRemoved`.

The window always shows the current six-digit passcode. After a device pairs, the code changes and the listener restarts. Trusted devices are listed by `FerryDeviceID`. The handshake does not carry a name. Unpair deletes that key, closes that peer's connection, and restarts the listener.

`FerryPairing.receive` still does the handshake. On `.paired` or `.trusted`, the same `NWConnection` is handed to `FerryDocumentServer` and is not cancelled. Hello is required before list or fetch. Each device has one connection; a new one replaces the old. Change notices go only to peers that have said hello. Cancelling the listener does not cancel connections that were already accepted.

`VendedFileSource`, `VendedDocumentRegistry`, `SecurityScopedFileSource`, and `FerryDocumentServer` live in FerryKit. The app owns the screen models and the views. Each screen model has a lifetime test.

## Why

The product is a menu bar server that hands the latest bytes to paired devices. Holding a bookmark instead of the text means an edit on disk is the edit that is served, and a force-quit still drops the list. The parent bookmark and the directory watch exist because editors save markdown by replacing the file. The status icon cannot be a drop target without leaving the public `MenuBarExtra` API, so the window that is already on screen takes the drop, and one click opens the menu bar panel for the same purpose. Document traffic stays on the connection pairing already started: the trusted handshake reads no application bytes, and closing that connection was only how step 3 ended the exchange.
