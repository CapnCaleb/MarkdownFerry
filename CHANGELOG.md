# Changelog

The iPhone and iPad app and the Mac app share a version number.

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
