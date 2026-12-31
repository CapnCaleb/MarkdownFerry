# MarkdownFerry build plan

## What it is
- **Mac app (server only):** a menu bar item you drag `.md` files onto, or point at folders to watch. Its window just lists the docs being vended and the watched folders, each with a quick remove. It holds any number of docs and hands the latest copy of each to paired devices on request. It reads the file fresh on every request, so edits on disk are picked up without reimporting. It never renders markdown. Signed with Developer ID and notarized, not on the App Store.
- **iOS/iPadOS app (viewer):** finds the Mac on the local network, pairs once with a passcode, lists the Mac's docs, and opens each one in memory only. It can also open local files under the same rules. History lists file names by computer. Clips and notes make a review that goes back to the Mac. Multi-window, header outline navigation, a few themes. Free and open source.

## Ground rules (project rules win over general preferences)
- Docs, clips, and notes live only in memory on iOS and iPadOS. Document text is not written to disk, a cache, SwiftData, or state restoration. Background and foreground keep the doc; a force-quit or memory eviction loses it. History is the exception: file names, computer names, and open dates only.
- Not meant to be truly secure, just a good citizen: pairing passcode once, trust remembered in the Keychain on both sides, no export or share sheet for the document, app-switcher snapshot hidden. Screenshots and text selection are allowed. There is no Copy. A review leaves the device only when it is sent.
- Theme: the last pick is saved in UserDefaults and applies to docs opened after that; already-open docs keep their own theme.
- Renderer: system text rendering with real partial text selection. Clip hangs off the selection menu. Apple's `swift-markdown` parses the doc and gives the header outline. ZeroKit is dropped; it should never hold the app back.
- From Caleb's preferences: newest APIs (iOS/macOS 27), SwiftUI first, `@Observable` with one source of truth, logic in a local Swift package with thin app targets, `docs/ownership.md` kept current, typed throws at public boundaries, Swift Testing, lifetime tests for every screen model, no magic numbers or runtime measuring, 0% CPU at idle, 0 warnings.
- Agents work on a named branch per step and never commit to main. Each step ends with a clean `xcodebuild` build and test run.

## Shape
- `MarkdownFerry.xcodeproj` holding the apps and the local package.
- Targets: `MarkdownFerry` (iOS/iPadOS viewer) and `MarkdownFerryServer` (macOS).
- Local package `FerryKit`: shared message types and framing, discovery, pairing and trust, the viewer's in-memory doc store and outline parsing, and the history of opened names.

## Steps (one headless agent run each)

The first ten steps are done. Later follow-ups are recorded in decisions 0011 to 0022.

1. **Scaffold.** Done. Workspace, the two app targets, the `FerryKit` package with test target, `docs/ownership.md`, `docs/decisions/`. Both apps build and launch to an empty screen.
2. **Protocol.** Done. Message types (hello, list docs, fetch doc, doc changed), length-prefixed framing over Network.framework, doc identity plus content hash for versions. Unit tests over an in-process loopback.
3. **Discovery and pairing.** Done. Bonjour service with peer-to-peer enabled so it works on Wi-Fi that isolates devices. Mac shows a short passcode from its menu bar window; first connection proves it, then both sides store a long-term key in the Keychain and later connections use it silently. Unpair on either side. Local network usage strings.
4. **Mac server app.** Done. Menu bar item that accepts drops, window listing vended docs (no limit) with remove, trusted devices list with unpair, fresh file read per request, file-change notice to connected devices.
5. **iOS browse and fetch.** Done. Pick a Mac, pair, see its docs, open one into a new window. Each window owns its doc in memory; reopening always fetches the latest. Windows restored after relaunch show that the doc is gone instead of restoring content.
6. **Renderer and navigation.** Done. Parse with `swift-markdown`, render with the system text stack: first check whether a read-only SwiftUI text view supports partial selection and custom selection-menu actions, and fall back to a read-only TextKit 2 text view only if it doesn't. Header outline with jump-to, scroll under system bars.
7. **Themes.** Done. A few color and background themes, picker, UserDefaults last pick, per-doc theme captured at open.
8. **Privacy polish.** Done. App-switcher cover, no share or export, local file opening read straight into memory.
9. **Finish.** Done. Lifetime tests, idle CPU check, Instruments allocations pass, notarization script for the Mac app, README. See `docs/decisions/0009-finish.md`.
10. **History and on-device file opening.** Done. The viewer opens on History. A plus button picks a markdown file and reads it into memory. Opened names are listed by computer, newest first, with a filter. Only the file name, the computer name, and the date are stored. See `docs/decisions/0010-history.md`.

## After the first ten

15. **Review mode.** Done. Clip replaces Copy. Each document window has a review of clips and notes. It goes back to the document's Mac over the paired connection, or through the share sheet for a local file. The Mac saves it in Documents and lists it. See `docs/decisions/0018-review-mode.md`, `0019-review-message.md`, and `0020-received-reviews.md`.
16. **Pairing on the Mac.** Done. The Mac app keeps its pairing keys in the login keychain, which needs no provisioning profile, and is signed by the team. The separate workspace is gone. See `docs/decisions/0021-mac-login-keychain.md`.
17. **Watched folders.** Done. The Mac watches any folder, such as a project's `.ferry`, and vends its markdown live. The phone shows a section per folder, newest modified first. Protocol version 3. See `docs/decisions/0022-watched-folders.md`.
18. **Chosen reviews folder.** Done. The Mac saves reviews in a folder the person picks, with no sandbox exception, and tells the phone when there is none. See `docs/decisions/0025-chosen-reviews-folder.md`.
21. **Tables and pairing states.** Done. A paired Mac that is away is shown as unreachable and is connected again when it is back. Tables are drawn as tables and open full screen. See `docs/decisions/0027-unreachable-is-not-unpaired.md` and `0028-tables.md`.
