# 0009. Finish

Accepted for step 9. Supersedes nothing in 0001–0008. Those records stay as they were written.

## Decision

Releasing a long-lived owner closes what it started.

`FerryBrowser` and `FerryAdvertiser` cancel from `deinit`. The Network.framework object is held beside the main-actor state, because `deinit` does not run on the main actor. Their callbacks capture `self` weakly, including the hop back to the main actor. `ViewerSession` and `ServerSession` release those objects with themselves.

`FerryDocumentClient`'s read loop and `FerryDocumentServer`'s session loop call back into the owner only between receives. The task does not keep the owner alive while it waits. Dropping the client cancels the read. Dropping the server cancels admitted connections, which it already did, and now the session task can actually end. A change notice still copies the pipes it needs and then sends without holding the server across the write.

A document window removes its notice handler when the window is released. The handler was already weak. The load task fetches without holding the window across the fetch.

An incoming Mac connection does not keep `ServerSession` alive for the handshake. The handshake task holds the pairing object, not the session. If the session is already gone when the handshake finishes, the connection is cancelled. `deinit` cancels any handshake still in progress.

No timer, poll, or repeating animation was added. The pairing timeouts are still the one-shot handshake limits from step 3. File watches are still dispatch sources. Bonjour is still the browser and the listener. `ProgressView` is on screen only while a browse or a connection has not settled.

The Mac target already has `ENABLE_HARDENED_RUNTIME` set, for Debug and for Release. `scripts/release-mac.sh` archives `MarkdownFerryServer` in Release, exports with Developer ID signing, submits that zip with `xcrun notarytool submit --wait`, staples, and zips the stapled app. `MARKDOWNFERRY_TEAM_ID` and `MARKDOWNFERRY_NOTARY_PROFILE` come from the environment. The script is not run from this step. The iOS app is an App Store archive, not this script.

A 12 second headless Leaks trace of the Debug menu bar app recorded with `xcrun xctrace record --template Leaks --no-prompt` and finished without a permission prompt. The leak run held one snapshot and an empty class map, so no leaked objects were recorded. Instruments 27 does not export that Leaks table through `xctrace export`. The README release checklist still has the Release-build Leaks and Allocations steps to run in the Instruments app before shipping.

Lifetime tests cover the viewer session, the Mac library, a document window (including one that is watching notices, a themed window, and a local file), the three Mac screen models (including devices backed by a store), the browser, the advertiser, a started connection, pairing, a watched security-scoped file, a document client whose read loop is running, a document server with an admitted connection, and a Mac link that has asked for a passcode.

## Why

A window that cannot be released keeps the document after the reader closed it. A browser that is not cancelled keeps browsing after its owner is gone. Holding `self` across `await next()` was that leak: the task owned the object, and the object owned the task, so `deinit` never ran. The release script stays outside the project settings so the repo still has no team ID and no notary secret.
