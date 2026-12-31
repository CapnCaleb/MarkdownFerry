# Changelog

The iPhone and iPad app and the Mac app share a version number.

## 1.0.2 (December 31, 2026)

### iPhone and iPad

- A paired Mac that is off or can't be reached no longer asks for a code. The app says that MarkdownFerry Server isn't reachable, offers Try Again, and connects by itself when the Mac is back.
- The code screen appears only for a Mac that isn't paired, or one that no longer recognizes the device, and it says which.
- Fixed about 1 in 19 devices being asked for a code every time they connected. If yours was one of them, update both apps.
- Paired Macs stay in the Macs list while they are away.
- Pair is now only in the navigation bar, and is available once all six digits are entered.
- Tables are drawn as tables, with a header row, alignment, and formatting. Wide ones scroll sideways, and any table opens full screen to scroll and zoom.

### Mac server

- Devices are told when the Mac wakes, so they connect again.
- After Reset Pairing, a paired iPhone or iPad recognizes the Mac and asks for its new code.

## 1.0.1

### Mac server

- Added Quit MarkdownFerry to the window and the menu bar panel. Command-Q works in both.
- Quitting stops advertising, closes connections, and lets go of files and folders first.
- When the Mac can't read its pairing keys from the Keychain, the window says so, and says whether the request was denied. Before, pairing stopped working until the app was reopened.
- Added Try Again, which reads the keys again without reopening the app, and Reset Pairing, which deletes them and makes new ones.
- The window appears while macOS is still asking about the Keychain.

### iPhone and iPad

- No changes. The version number matches the Mac app.

## 1.0

- First release.
