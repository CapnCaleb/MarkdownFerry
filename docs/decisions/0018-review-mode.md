# 0018. Review mode, and Clip instead of Copy

Accepted. Supersedes the parts of 0006, 0008, and 0014 that keep Copy in the selection menu, and the rule in 0008 that nothing is shared. The document itself still has no share and no drag-out. The rest of those records stands, and they are not rewritten.

## Decision

### The selection menu

`SelectionMenu` puts Clip first, drops Copy and Share, and keeps the rest of what the system suggests: Look Up, Translate, Search Web, and so on. The same menu is used in the document and inside a code block. Cmd-C is refused as well, through `canPerformAction`, so a hardware keyboard does not bring Copy back. The viewer no longer writes to the pasteboard.

A clip is a list of quotes. A selection that runs through prose and a code block becomes one item with a prose quote, a code quote with its language, and so on, in order. A diagram inside a longer selection is quoted as its source. A drawn diagram has no Clip of its own.

A clip gives a success haptic and a short "Clipped" capsule. The Review button in the toolbar carries the number of items.

### The review

Each document window has one review, `ReviewModel`, over `ReviewDraft` in FerryKit. Items keep the order they were added until they are moved. An item is a clip with an optional note, or a note alone. Deleting is a swipe, reordering is edit mode, and Discard asks first.

A review is held in memory and released with its window. It is never written to disk on the iPhone or iPad. It survives backgrounding and is lost with a force-quit, like the document. Reloading a document keeps its review. Closing a document on iPhone with unsent items asks first. The review sheet covers itself while the scene is not active.

### Where a review goes

- A document from a Mac goes back to that Mac over the paired connection (0019). There is no share sheet. Items are cleared only after the Mac says the file is saved. A failure keeps them and Send tries again. Anything added while a send is under way stays for the next review.
- A document opened on the device goes through the system share sheet as a `.md` file. `SharedReview` hands over data, not a file, so the viewer writes nothing. The review is not cleared afterward, because the share sheet does not say whether the file arrived.

### The file

`ReviewMarkdown` in FerryKit writes it, and the Mac writes that text without rendering it. It is markdown a person can read, with stable ids an agent can answer to:

    ---
    review: 0159e3a0-359c-43ac-94c4-50495826ff16
    document: "PLAN.md"
    mac: "MacBook Pro"
    version: 768a8033ff8697af09c54c6f745a78e49022dc1e03dc277cb70d78bbfd391588
    created: 2026-12-28T22:59:58Z
    items: 3
    ---

    <!-- item 1: f9589a14-2995-429a-a884-013505271ea6 -->

    > drag .md files onto. Its window just lists the docs

    Say what happens when two docs have the same name.

`version` is the content hash of the document on screen when the review was made. An item clipped from an earlier version names that version in its comment. `mac` is absent for a file opened on the device. Code is a fence with its language, and the fence is longer than any run of backticks in the code. The file is named `<document> review <first 8 of the id>.md`.

## Why

Copy took text out of the app one piece at a time and lost where it came from. The point of reading a plan on a phone is to answer it, so the selection leads to a review that carries the document's name and version.

The quote is what the reader saw, not the markdown behind it. The renderer keeps no map back to source ranges. An agent can find the passage from the text and the version.

A review per window matches a document per window. A shared one would mix documents that belong to different Macs.

## Limits

- Opening another document through Open In on iPhone replaces the current one and drops its unsent review.
- A quote has no line number.
