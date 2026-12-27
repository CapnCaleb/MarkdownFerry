# 0010. History

Accepted for step 10. Supersedes the memory-only wording in 0001 and the disk-write audit in 0008 only for the history file described here. Those records are not rewritten. Document text is still never written.

## Decision

History is a deliberate, narrow exception to the memory-only rule: only file names, computer names, and open dates are stored, never document contents.

The viewer opens on History. Macs is the other tab, so the Mac list, pairing, and a Mac's library stay where they were. Both tabs are on screen at launch. History's navigation title is "History". The empty state is a `ContentUnavailableView` titled "No Documents Opened Yet" with `clock.arrow.circlepath`.

The plus button is `Image(systemName: "plus")` in History's navigation bar, with the accessibility label "Open File". It presents the same `fileImporter` as before (`LocalMarkdownFile.readableTypes`, one file, cancel ignored). A success calls `ViewerSession.openFile(at:)`, then `openWindow`. The "Couldn't Open" alert is unchanged. The folder button on the Mac list is gone, so there is one Open File control. Open In still arrives at the main scene's `onOpenURL` and uses that same open path. A local file is still read into memory with no bookmark, and it still opens in its own window.

A row is the file name, plus the date and time of the last open as secondary text. The date is a formatted string. It does not use a relative style, so it does not tick. The row is not a button and has no chevron. Tapping it does nothing, because the document is not stored. There is no sort control. Sections are one per computer, newest open first. Rows inside a section are newest first. When two dates match, computer names and then file names stay in ascending order so the list does not jump. That tie-break is not a second sort the reader can pick. There is no cap.

A file opened from a Mac's library is recorded at the tap, with `DocumentListing.displayName` and `MacLibraryModel.macName` (the advertised name `DiscoveredMac` already shows). A local file is recorded only after `LocalMarkdownFile.read` succeeds, with the document title, under "On This iPhone" or "On This iPad" from `UIUserInterfaceIdiom`. `openLocal` and `makeDocumentWindow` do not record. A restored window stays on the gone state and adds no row. Opening the same file name from the same computer again replaces that row's date. The same name from two computers is two rows.

The filter is a toolbar menu, `line.3.horizontal.decrease.circle`, filled when a computer is selected. It lists "All Computers" and each computer that has a row, newest first. It is not written to the file. Choosing one computer shows that section. Swipe-to-delete removes one row. The last row of a computer removes that section, and if that computer was the filter, the filter returns to All Computers. Clear History is in a toolbar menu and asks before it removes every name. It does not delete any document.

`OpenHistory` in FerryKit owns the entries, the order, dedupe, filtering, and the rule that an unknown computer means all computers. `OpenHistoryStore` reads and writes a JSON array of `fileName`, `computerName`, and `openedAt`. The viewer points it at Application Support `MarkdownFerry/history.json`, not Documents, so Files does not show it. The file is created on the first recorded open, not at launch. A missing file is an empty history. Extra keys in an old file are dropped on the next save. `HistoryModel` is the screen model. It holds the filter and the store. UserDefaults still stores only the theme identifier. The Keychain is unchanged. The Mac app is unchanged. Nothing is scheduled.

FerryKit tests cover order, dedupe, filtering, delete, clear, and a temporary-file round trip. `HistoryModel` has a lifetime test.

## Why

The reader wants to see which computer a document was opened from, and to open a markdown file that is already on the device. The text is still the privacy boundary from step 1. A name, a computer, and a date are not the document. Putting them in their own JSON file leaves UserDefaults as the theme identifier alone and stays out of SwiftData. Application Support is not the Documents directory, so the file is not a document in Files. A history row cannot open the document, because that would require a path or the text, and this step stores neither. Tabs keep History and the Mac list both on screen, which is the system pattern for two peer sections, and it leaves the Mac split view out from under another navigation stack.
