# 0020. Where the Mac keeps received reviews

Accepted. Adds to 0004. The Mac app still renders no markdown and still keeps its vended list in memory.

## Decision

### The folder

A received review is saved in `~/Documents/MarkdownFerry Reviews/`, which is made when the first one arrives. `ReviewFolder` in FerryKit does the writing. A review sent twice replaces its own file. A different file that already has the name is left alone, and the new one gets the full id in its name. Names from the network are cleaned before they are used, so one cannot leave the folder.

### The list

The server window lists the reviews received since the app was opened, newest first: file name, document, device, and time. The list is not saved. The files are the record.

A row drags out as a `.md` file. Its menu saves a copy to Downloads, saves a copy to the Desktop, shows the file in Finder, or removes the row. Removing a row leaves the file. A copy never replaces a file that is already there.

### Entitlements

The app stays sandboxed. Each new entitlement is the narrowest one that does the job:

| Entitlement | For |
| --- | --- |
| `temporary-exception.files.home-relative-path.read-write`, `/Documents/MarkdownFerry Reviews/` only | Saving with nobody at the Mac. The sandbox has no entitlement for Documents, and a folder picked by hand would have to be picked before the first review could arrive. |
| `files.downloads.read-write` | Save to Downloads. |
| `files.user-selected.read-write` | Save to Desktop. There is no Desktop entitlement, so this opens a save panel already at the Desktop. Vended files are still only read. |

The temporary exception would need a justification on the Mac App Store. This app ships with a Developer ID (0001). macOS may also ask once for access to Documents, and `NSDocumentsFolderUsageDescription` says why.

### The notification

A quiet notification names the document and the device, and never quotes the review. It uses provisional permission, so nothing asks, and it goes to Notification Center without a banner or a sound.

### Debug builds

`DebugServerFixture` and `-MFMac` in the viewer let a send be checked from the command line: a document to vend, pairing keys in memory, a picture of the app's own window, and a server at a loopback port. They are compiled out of Release.

## Why

An agent on the Mac needs a fixed place to look, and Documents is one a person can find. The app's container would need no entitlement, but nobody looks there. Saving the list would mean bookmarks or paths on disk for files the Finder already shows.
