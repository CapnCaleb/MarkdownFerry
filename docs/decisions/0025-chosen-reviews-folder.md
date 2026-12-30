# 0025. The reviews folder is chosen, and the sandbox exception is gone

Accepted for step 19. Supersedes these parts of earlier records, which are not rewritten:

- 0020: the fixed folder `~/Documents/MarkdownFerry Reviews/`, making it when the first review arrives, the temporary exception, and the Documents usage description. The list, the row's menu, drag-out, and the other entitlements stand.
- 0019: `reviewNotSaved` had no fields. It can now carry a detail.
- 0022: every folder bookmark was read-only. A watched folder's still is.

## Decision

### Choosing the folder

The person picks the folder in an open panel, from Choose Folder or Change in the Reviews section. It is an `NSOpenPanel` because SwiftUI's file importer has no New Folder button. It starts at the present folder, or at `~/Documents/MarkdownFerry Reviews` when there is none. The sandbox does not say whether that folder exists, and naming it as the starting point needs no entitlement.

Nothing moves the old files. Someone who used an earlier version picks the same folder once and carries on. A folder that cannot be written in is refused, and the earlier choice stays.

### Remembering it

`ServerReviewsFolder` keeps a read-write security-scoped bookmark with the last name and path in UserDefaults, through the same `FolderBookmark` as watched folders. `FolderAccess` in FerryKit holds the sandbox access and ends it on release. The folder's access is held while it is the chosen one, and by each listed review, so a row still copies and drags after the folder changes.

The bookmark follows a folder that is moved, and is replaced when it is stale or the folder moved. A folder that is deleted, in the Trash, or on a disk that is not connected is unavailable. It is not made again, because the person decided where it goes. It is looked for again when a review arrives, when the window appears or becomes active, and when a disk is mounted. Nothing polls and nothing watches it.

### A review with nowhere to go

The Mac does not save it, and does not hold it. The phone still has it.

- The phone is told, and says "Choose a reviews folder on <Mac>, then send again." Every item stays.
- The Mac opens its window, or brings it above other windows, without becoming the active app. The Reviews section shows the warning and which device tried.
- A notification says the same, under the provisional permission from 0020. One notice stands for all refusals.
- The open panel never opens by itself. It takes the keyboard, and nobody may be there. It waits for the button in the warning.

### The protocol

Still version 3. The message is

    {"kind":"error","reason":"reviewNotSaved","detail":"noReviewsFolder"}

A new reason would have been malformed to an older version 3 viewer, which then drops the connection and says the Mac cannot be reached. An older viewer ignores `detail` and says the Mac could not save the review. A newer viewer ignores a detail it does not know. An older Mac never sends one.

### Watched folders

A watched folder can be picked as the reviews folder. That is the person's choice, and the only way this app writes into one. The two bookmarks are separate: the watched one stays read-only, and the reviews one allows writing. Reviews saved there are markdown in a watched folder, so they are vended like the rest.

### Entitlements

No temporary exception is left. The app has the sandbox, network client and server, `files.downloads.read-write` for Save to Downloads, and `files.user-selected.read-write` for the reviews folder and Save to Desktop. A read-write bookmark survived a relaunch and a rename with these alone, in a team-signed build on macOS 27.3. Saving in a chosen folder inside Documents raised no permission request.

### The review sheet's Done

The viewer had Done in the keyboard toolbar. It floated over the trash button. While a note has the focus, Done is now the only trailing button in the navigation bar, and the bottom buttons are hidden. When the focus ends for any reason, everything comes back.

## Why

The exception needed a justification on the Mac App Store, and it was there only to avoid asking once. Asking once also lets the person keep reviews where their agent looks.

## Limits

- Reviews cannot be received until someone has been at the Mac once.
