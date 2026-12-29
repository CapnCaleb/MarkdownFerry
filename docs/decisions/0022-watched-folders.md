# 0022. Watched folders

Accepted for step 17. Supersedes these parts of earlier records, which are not rewritten:

- 0002 and 0004: `documentChanged` carried an id and a hash. It now carries the whole listing.
- 0004: the Mac wrote its list nowhere. Dropped files are still forgotten on quit. Watched folders are remembered.
- 0019: the protocol was version 2. It is version 3.

## Decision

### What is watched

The Mac watches any folder chosen with Watch Folder or dropped on the window. `.md` and `.markdown` files in it and its subfolders are vended. Names beginning with a period, the contents of packages, and symbolic links are skipped. The watched folder itself may begin with a period, because `.ferry` at a project's root is the folder this is for. The panel shows hidden files for the same reason.

A folder named `.ferry` is shown under its parent's name, which is the project. Any other folder is shown under its own name. Two folders can have the same name; their ids keep them apart.

Nothing is written into a watched folder. The bookmark is made read-only, so the sandbox enforces it.

### Remembering folders

Each folder has a `WatchedFolderID`, minted once, and a security-scoped bookmark. They are saved in the app's UserDefaults with the last name and path, which are shown when the folder cannot be found. No file name and no text is saved. A stale bookmark, or one whose folder moved, is replaced.

No entitlement was added. `com.apple.security.files.user-selected.read-write` was enough to save a bookmark, quit, and open it again, in a team-signed build on macOS 27.3. `com.apple.security.files.bookmarks.app-scope` was tried and changed nothing. Test this with a plain build: `xcodebuild test` signs the app with an extra exception that lets it read other paths.

A resolved bookmark's access has to be started before anything about the folder is checked. Until then the sandbox says it is not there.

### Noticing changes

`FolderWatcher` uses FSEvents with file-level events. An event that cannot affect the markdown, such as one inside `.git`, is dropped. Any other starts a one-shot delay of 0.3 seconds, which starts over with each event for up to 2 seconds. Then the folder is scanned on a background queue and compared with what was there, by path. A file is read again only if its inode, size, modification time, or change time is different. There is no repeating timer.

- A file modified in the last 0.25 seconds is left for one more scan. A new file that is empty is not announced.
- A file that is not UTF-8 is not vended. The folder's row names it.
- A file keeps its `DocumentID` for as long as it stays at its path, including through an atomic save. A rename is a removal and an addition. Matching by inode would be possible, but an open document would then change its name under the reader.
- A new date with the same text is announced too, because the phone sorts by date. The open document does not offer a reload for it.

### Folders that move or go away

The bookmark follows a folder that is moved or whose project is renamed. Its documents keep their ids, and the section takes the new name. A folder that is deleted or put in the Trash is unavailable: its documents leave the phones, and its row stays until Stop Watching. If a folder is made again at the same path, it is watched again.

The sandbox does not let FSEvents watch the folders above the watched one. Renaming the project therefore sends no event until something in the folder changes. So the location is also checked when a phone asks for the list, when a document cannot be read, when the Mac window opens, and when a disk is mounted.

### The protocol

Version 3. Each `DocumentListing` has an `origin`: `dropped`, or `folder` with the folder's id, its display name, and the file's path inside it. `documentAdded` and `documentChanged` carry a `listing`. Another version is refused at hello, as before, and the viewer's message for that did not need to change.

`documentChanged` carries the listing so that the phone has the new date and can move the row without asking for the list again.

The registry does not read a watched file when a phone asks for the list. The watcher already reported it. It is read on fetch, as dropped files are.

### The viewer

`DocumentSection` in FerryKit makes the sections: watched folders by name, then Dropped Files. A group with no documents has no section. A folder's documents are newest modified first, with a relative time and the subfolder. The time is redrawn once a minute while it is on screen.

### Drops

The window asked for the file representation of a dropped file URL. That is a temporary file with the URL written in it, so a dropped markdown file was refused. It now asks for the URL itself. Each item of a drop is sorted into files and folders, so a drop can mix them. A test drops both on the real window.

## Why

FSEvents watches a whole tree with one stream. A `DispatchSource` needs an open descriptor for every folder and says nothing about which file changed.

Scanning and comparing means the result does not depend on the order, number, or kind of events, which editors and agents all produce differently.

## Limits

- After a project is renamed, the first document opened on a phone that had not refreshed can fail once. That failure makes the Mac look again, and Try Again works.
- A folder that is unavailable at launch has no sandbox access. If it comes back, it is found at the next check, not at once.
- History on the phone still keeps one row per file name on a Mac, so files with the same name in two projects share a row.
- The list is one frame of at most 8 MiB, which is tens of thousands of files.
