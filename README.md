# MarkdownFerry

Read markdown from your Mac on your iPhone or iPad.

MarkdownFerry is a hobby project by one indie developer, Caleb. It was built to help with planning and reviewing the markdown files that AI coding tools produce, such as plans, specs, and design docs. The idea is to read them away from your desk, for example on a walk, and send review notes back.

It is free and open source under the MIT license. It comes with no warranty and no guaranteed support. Issues and pull requests are welcome, and responses are best-effort.

## How it works

- The Mac menu bar app shares the files you drop on it, or the folders you ask it to watch, such as a project's `.ferry` folder. Files from a watched folder are listed newest modified first.
- You pair an iPhone or iPad once with a six-digit passcode over your local network. After that, the two remember each other.
- Documents are read in memory only and are never saved on the iPhone or iPad. If the app is force-quit, open the document again to get the latest copy from the Mac.
- In review mode, you clip quotes and add notes, then send them back to the Mac as a markdown file.

## Highlights

- Reading themes: Automatic, Paper, Sepia, Night, and Gridglow.
- A heading list that jumps to any heading in the document.
- Syntax highlighting for fenced code blocks in common languages.
- Tables that scroll sideways when they are wide, and open full screen.
- Mermaid diagrams drawn on the device, with a full-screen view you can pinch to zoom.
- A history of the names of documents you have opened, grouped by the computer they came from.
- Markdown and plain-text files on the iPhone or iPad can be opened directly, and they are kept in memory the same way.

## Getting it

- **iPhone and iPad app:** coming soon to the App Store.
- **Mac server:** available as a download from [GitHub Releases](https://github.com/CapnCaleb/MarkdownFerry/releases/latest). The Mac app is not on the Mac App Store.
- **From source:** see [For developers](#for-developers) below.

The iPhone and iPad app needs iOS 27 or later, and the Mac app needs macOS 27 or later. Both devices need to be on the same Wi-Fi network.

## Using it with AI tools

1. Have your coding agent write its plans and docs into a `.ferry` folder at the project root. This takes custom instructions in your agent's prompts.
2. In the Mac app, click Watch Folder and choose that `.ferry` folder. It shows up on the phone as a section named after the project.
3. Read the documents on your phone or iPad, and clip the passages you want to comment on and add notes.
4. Send the review back to the Mac, then paste the saved review markdown into your agent so it can answer each point.

## Links

- [Privacy Policy](https://capncaleb.github.io/markdown-ferry-site/privacy/)
- [Terms of Use](https://capncaleb.github.io/markdown-ferry-site/terms/)
- [Support](https://capncaleb.github.io/markdown-ferry-site/support/)

## License

MarkdownFerry is released under the [MIT license](LICENSE). The third-party code it uses is listed under [Third-party notices](#third-party-notices).

---

## For developers

MarkdownFerry is two apps. The Mac app sits in the menu bar. Drag a markdown or plain-text file onto its window and it vends that file to a paired iPhone or iPad. It can also watch a folder, such as a project's `.ferry`, and vend the markdown in it as it changes. The viewer finds the Mac on the local network and lists those files. On iPhone a document opens inside the app. On iPad it opens in its own window. History lists the names of files you have opened, under the computer they came from. The text stays in memory. Clip passages as you read, add notes, and send the review back to the Mac as a markdown file. The Mac app never renders markdown.

The Mac app is meant to be signed with a Developer ID and notarized, and distributed outside the App Store. The iPhone and iPad app is free and open source.

## Privacy

A document's text lives only in memory. It is not written to disk, a cache, SwiftData, or state restoration. Backgrounding keeps the text. A force-quit or a memory eviction drops it. On iPhone, closing the document drops it too. On iPad, a window the system restores after relaunch shows that the document is gone.

The viewer keeps a history of what you opened: the file name, the computer name, and the date. That list is saved on the device. It does not include the document, the path, or a bookmark. The last reading theme is the only thing stored in UserDefaults, and it is only the theme's name. A document uses that theme when it opens. An open document keeps its theme when another document picks a different one.

Pair once with the six-digit code on the Mac. Both sides remember a long-term key in the Keychain on that device. Later connections use the key and do not ask again. Unpair on either side forgets that key.

While a document window is inactive or in the background, that window covers the page and clears the title, so the app switcher does not show the text. Screenshots of an active window are not blocked. You can select text and clip it into a review. There is no Copy, no share sheet for the document, and no drag-out of it.

A review is your clips and notes. It is in memory on the iPhone or iPad, like the document, and a force-quit drops it. It leaves the device only when you send it: to the Mac the document came from, over the paired connection, or through the share sheet for a file opened on the device. The Mac saves it as a file.

This is meant to be a good citizen, not a high-security vault.

The Mac app remembers which folders it watches. It never writes into one, unless you choose it as the reviews folder.

## Watched folders

Point the Mac at a folder where plans and docs are written, by you or by an agent. Click Watch Folder, or drop the folder on the window. A folder named `.ferry` at a project's root is the usual place, and it is listed under the project's name. Any other folder works and is listed under its own name.

`.md` and `.markdown` files are vended, including those in subfolders. Hidden files, hidden subfolders, packages, and symbolic links are skipped. On the phone each folder is a section, newest modified first, and it updates as files are added, edited, and deleted. Files dropped by hand are in their own section.

Folders are watched again when the app is reopened. Each row has buttons to show the folder in Finder and to stop watching. A folder that is moved is followed. One that is deleted, or on a disk that is not connected, is marked unavailable. Details are in `docs/decisions/0022-watched-folders.md`.

## Reviews

Select text in a document or a code block and choose Clip. The Review button in the toolbar shows how many items the review has. Open it to add a note to a clip, add a note on its own, swipe to delete, or reorder with Edit.

For a document from a Mac, Send returns the review to that Mac. It is cleared once the Mac has saved it. If the Mac cannot be reached, the review stays and you can send it again. For a file opened on the device, the button is the system share sheet.

Choose a reviews folder on the Mac first, with Choose Folder in its Reviews section. `MarkdownFerry Reviews` in Documents is suggested, and the panel can make a new folder. The Mac remembers it, and follows it if you move it. Until there is one, reviews are not saved: the phone says so and keeps the review. Details are in `docs/decisions/0025-chosen-reviews-folder.md`.

The Mac saves each review in that folder and lists the ones received since it was opened. Drag a row out as a `.md` file, or use its menu to save a copy to Downloads or the Desktop, show it in Finder, or remove it from the list. Removing a row keeps the file.

The file names the document and its version, and gives every item an id, so an agent can answer each one. The format is in `docs/decisions/0018-review-mode.md`.

Both apps have to be updated together. A viewer and a Mac app on different protocol versions refuse to connect.

## Diagrams

A fenced block tagged `mermaid` is drawn as a diagram in the document's theme. Tap it to open it full screen, then pinch, drag, or double-tap to zoom. A diagram that cannot be drawn is shown as its source. Diagrams are drawn on the device by a bundled copy of mermaid.js that has no network access, and they stay in memory like the rest of the document.

## Tables

A table keeps its columns readable. One that is wider than the page scrolls sideways, and the button at its corner opens it full screen, where it scrolls both ways and pinches to zoom. Select text in a cell to clip it. Details are in `docs/decisions/0028-tables.md`.

## Build and run

Open `MarkdownFerry.xcodeproj` in Xcode. The viewer scheme is `MarkdownFerry`. The menu bar scheme is `MarkdownFerryServer`. Both need the iOS 27 and macOS 27 SDKs. If you are not on the project's team, choose your own under Signing & Capabilities for both apps and their tests. An ad hoc Mac build makes macOS ask for its pairing keys again after each rebuild.

From the repo root:

```sh
xcodebuild -project MarkdownFerry.xcodeproj -scheme MarkdownFerry -destination 'generic/platform=iOS Simulator' build
xcodebuild -project MarkdownFerry.xcodeproj -scheme MarkdownFerryServer -destination 'platform=macOS' build
```

The viewer's icon is `MarkdownFerry.icon`. The menu bar app's icon is `MarkdownFerryServer.icon`. Open either one in Icon Composer to change it, then follow `docs/decisions/0024-server-app-icon.md`.

Run the viewer on an iPhone or iPad simulator, and run the menu bar app on this Mac. FerryKit's tests are `swift test` inside `FerryKit`.

The first time each app looks at the local network, the system asks for permission. Both apps declare that use.

## Pair

1. Launch MarkdownFerryServer. Its window shows a six-digit code. The Dock icon stays hidden. Click the ferry in the menu bar to open the same window.
2. Drag `.md`, `.markdown`, `.txt`, or `.text` files onto that window, or use Add. Each row can be removed. The app reads the file again on every request, so a save on disk is what the phone sees next. Use Watch Folder, or drop a folder, to vend all of its markdown.
3. Launch MarkdownFerry on the iPhone or iPad. It opens on History. The Macs tab lists Macs on the network. Select one and type the code.
4. Open a document from the Mac. On iPhone it fills the app. On iPad it gets its own window. Its name is added under that Mac on History. Open it again and the viewer fetches the latest copy. Pull to refresh the Mac's list, or bring the library back to the foreground. History keeps one row per file name on that Mac, newest first.
5. The plus button on History opens a markdown or plain-text file on this device. It is read into memory. On iPhone it fills the app, and the close button dismisses it. On iPad it opens in its own window. The name is listed under On This iPhone or On This iPad. Open In does the same, including when Files launches the app. The viewer does not keep a bookmark. The reader toolbar has Review, the heading list, the theme, and scroll to top. Review stays visible the longest, then the heading list. Theme and scroll to top move into the overflow menu when the bar is short. Reload appears there when the Mac has a newer copy.
6. Filter History to one computer from the toolbar. Swipe a name to remove it, or clear the list. That removes names only.
7. Unpair from the phone's library or from the Mac's trusted-device list. The next connection needs a new code.
8. To quit the Mac app, click Quit MarkdownFerry at the bottom of its window or of the menu bar panel, or press Command-Q there. Devices cannot connect until it is opened again.

### If the phone can't reach the Mac

A paired Mac that is off, asleep, or on another network is shown as not reachable. Open MarkdownFerryServer on it, and check that both devices are on the same network. The phone connects by itself when the Mac is back, or when you tap Try Again. It asks for a code again only if the Mac no longer recognizes it, for example after Reset Pairing. Details are in `docs/decisions/0027-unreachable-is-not-unpaired.md`.

### If the Mac can't read its pairing keys

The Mac keeps its pairing keys in the login keychain. macOS may ask before MarkdownFerry uses them, once for each key, most often after a build from Xcode is replaced by the downloaded app or the other way around. Choose Always Allow each time.

If a request is denied or dismissed, the Pairing section says so, and devices cannot connect. Click Try Again to be asked again. If that does not help, Reset Pairing deletes MarkdownFerry's pairing keys from the Mac and makes new ones, and every iPhone and iPad has to pair again. Details are in `docs/decisions/0026-quitting-and-keychain-refusals.md`.

## License

MarkdownFerry is released under the MIT license. The copyright holder is Caleb. See `LICENSE`.

## Third-party notices

- **swift-markdown** and **swift-cmark**, linked by both apps. swift-markdown is Apache 2.0 with a Runtime Library Exception. swift-cmark is BSD-2-Clause, with some parts under other permissive terms in its `COPYING` file.
- **mermaid.js 13.0.0**, bundled unmodified in the iPhone and iPad app. MIT license, copyright (c) 2014 - 2026 Knut Sveidqvist. The full text is in `MarkdownFerry/Mermaid/mermaid-LICENSE.txt` and ships inside the app. Source: <https://github.com/mermaid-js/mermaid>.
- `mermaid.min.js` has no third-party dependencies. It contains code ported from other libraries. Their full notices are in the comment at the top of that file, which ships inside the app:
  - MIT: venn.js, ZenUML Core, sanitize-url, and mermaid-ascii.
  - ISC: d3-hierarchy and d3-format.
  - BSD-3-Clause: d3-sankey, d3-array, d3-shape, and fmin.

Everything bundled or linked is under a permissive license. No copyleft code is included.

The way diagrams are drawn was informed by [MarkEdit](https://github.com/MarkEdit-app/MarkEdit) and its preview extension (MIT). None of their code is included.

## Release checklist

- Run the FerryKit tests and both app test schemes. Every screen model has a lifetime test: a weak reference is nil after the owner is released.
- Leave the Mac app running with no file dropped and no phone connected. Its CPU should stay at idle. There is no timer and no polling loop.
- Instruments. A 12 second headless Leaks trace of the Debug app (`xcrun xctrace record --template Leaks --time-limit 12s --no-prompt --launch -- MarkdownFerryServer.app`) finished with one snapshot and an empty class map: no leaked objects. Before release, repeat that on the Release build in the Instruments app, because `xctrace export` on Instruments 27 does not list the Leaks table and an Allocations growth check is easier there:

  1. Build the Release app: `xcodebuild -project MarkdownFerry.xcodeproj -scheme MarkdownFerryServer -configuration Release -destination 'platform=macOS' build`
  2. In Xcode, choose Product → Show Build Folder in Finder, and open `Build/Products/Release/MarkdownFerryServer.app`.
  3. Quit any copy of MarkdownFerryServer that is already running.
  4. Open Instruments, choose the Leaks template, set the target to that Release app, record for about 20 seconds while the window is idle, and stop.
  5. Repeat with the Allocations template for about 20 seconds.
  6. Leaks should list no leaked objects from MarkdownFerry or FerryKit. Allocations should not show a block that keeps growing while the window is idle.
  7. If Instruments cannot attach, allow your terminal or Xcode under System Settings → Privacy & Security → Developer Tools, then record again.

- Notarize the Mac app. Hardened runtime is on for the MarkdownFerryServer target, including Release. Create a notarytool keychain profile, then run:

  ```sh
  export MARKDOWNFERRY_TEAM_ID=YOUR_TEAM_ID
  export MARKDOWNFERRY_NOTARY_PROFILE=YOUR_PROFILE_NAME
  scripts/release-mac.sh
  ```

  The script archives with Developer ID signing, exports, submits the app with `xcrun notarytool submit --wait`, staples the ticket, and writes `build/release/MarkdownFerryServer.zip`. The team ID and the profile name come from those two variables. The script does not contain a team ID, an Apple ID, or a password.

- Ship the iPhone and iPad app through App Store Connect. Archive the `MarkdownFerry` scheme in Xcode and upload that archive. It is not notarized with the Mac script.
