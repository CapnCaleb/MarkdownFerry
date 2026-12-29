#if os(macOS)

import CoreServices
import Foundation
import Testing
@testable import FerryKit

// MARK: - Names

@Test func aProjectFolderIsNamedAfterItsProject() {
    #expect(WatchedFolderName.displayName(for: URL(filePath: "/Users/me/Kestrel/.ferry")) == "Kestrel")
    #expect(WatchedFolderName.displayName(for: URL(filePath: "/Users/me/Kestrel/.ferry/")) == "Kestrel")
    #expect(WatchedFolderName.displayName(for: URL(filePath: "/Users/me/Kestrel/docs")) == "docs")
    #expect(WatchedFolderName.displayName(for: URL(filePath: "/Users/me/.notes")) == ".notes")
    #expect(WatchedFolderName.displayName(for: URL(filePath: "/.ferry")) == ".ferry")
}

// MARK: - Scanner

@Test func theScannerFindsMarkdownAndSkipsHiddenItems() throws {
    let project = try TemporaryProject()
    try project.write("one", to: "one.md")
    try project.write("two", to: "plans/next/two.markdown")
    try project.write("upper", to: "UPPER.MD")
    try project.write("no", to: "notes.txt")
    try project.write("no", to: "image.png")
    try project.write("no", to: ".hidden.md")
    try project.write("no", to: ".drafts/draft.md")
    try project.write("no", to: "plans/.secret/deep/draft.md")
    try project.write("no", to: "Bundle.app/Contents/readme.md")
    try project.write("", to: "empty.md")
    try FileManager.default.createDirectory(at: project.folder.appending(path: "folder.md"), withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(
        at: project.folder.appending(path: "link.md"),
        withDestinationURL: project.folder.appending(path: "one.md")
    )

    var scanner = FolderScanner(settleTime: 0)
    let result = try scan(&scanner, project.folder)
    #expect(Set(result.snapshot.files.keys) == ["one.md", "plans/next/two.markdown", "UPPER.MD"])
    #expect(result.snapshot.files["one.md"]?.contentHash == ContentHash(of: "one"))
    #expect(result.snapshot.skipped.isEmpty)
    #expect(!result.isUnsettled)
}

@Test func theScannerReportsAFileThatIsNotUTF8() throws {
    let project = try TemporaryProject()
    try project.write("fine", to: "fine.md")
    let bad = project.folder.appending(path: "bad.md")
    try Data([0xFF, 0xFE, 0xFD]).write(to: bad)
    var scanner = FolderScanner(settleTime: 0)
    let first = try scan(&scanner, project.folder).snapshot
    #expect(first.files.keys.sorted() == ["fine.md"])
    #expect(first.skipped == ["bad.md": .notUTF8])

    try project.write("now text", to: "bad.md")
    let second = try scan(&scanner, project.folder).snapshot
    #expect(second.files.keys.sorted() == ["bad.md", "fine.md"])
    #expect(second.skipped.isEmpty)
}

@Test func aFreshFileWaitsUntilItSettles() throws {
    let project = try TemporaryProject()
    try project.write("half", to: "plan.md")
    let written = try #require(FileStamp(path: project.folder.appending(path: "plan.md").path)).modifiedAt
    var scanner = FolderScanner(settleTime: 5)

    let early = try scan(&scanner, project.folder, now: written.addingTimeInterval(1))
    #expect(early.isUnsettled)
    #expect(early.snapshot.files.isEmpty)

    let later = try scan(&scanner, project.folder, now: written.addingTimeInterval(6))
    #expect(!later.isUnsettled)
    #expect(later.snapshot.files["plan.md"]?.contentHash == ContentHash(of: "half"))

    // An edit that is still fresh leaves the version that was there.
    try project.write("half and the rest", to: "plan.md")
    let edited = try #require(FileStamp(path: project.folder.appending(path: "plan.md").path)).modifiedAt
    let during = try scan(&scanner, project.folder, now: edited.addingTimeInterval(1))
    #expect(during.isUnsettled)
    #expect(during.snapshot.files["plan.md"]?.contentHash == ContentHash(of: "half"))
}

@Test func aDateInTheFutureDoesNotKeepAFileUnsettled() throws {
    let project = try TemporaryProject()
    try project.write("ahead", to: "ahead.md", modified: .now.addingTimeInterval(86_400))
    var scanner = FolderScanner(settleTime: 5)
    let result = try scan(&scanner, project.folder)
    #expect(!result.isUnsettled)
    #expect(result.snapshot.files.count == 1)
}

@Test func anEditThatKeepsTheSizeAndDateIsFound() throws {
    let project = try TemporaryProject()
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    try project.write("aaaa", to: "plan.md", modified: date)
    var scanner = FolderScanner(settleTime: 0)
    _ = scanner.scan(project.folder)
    try project.write("bbbb", to: "plan.md", modified: date)
    let result = try scan(&scanner, project.folder)
    #expect(result.snapshot.files["plan.md"] == FolderFile(contentHash: ContentHash(of: "bbbb"), modifiedAt: date))
}

@Test func aMissingFolderHasNoScan() {
    var scanner = FolderScanner(settleTime: 0)
    let result = scanner.scan(URL(filePath: "/tmp/MarkdownFerry-\(UUID().uuidString)"))
    #expect(result == nil)
}

// MARK: - Events

@Test func onlyEventsThatCouldChangeTheMarkdownMatter() {
    let root = "/p/.ferry"
    let file = kFSEventStreamEventFlagItemIsFile | kFSEventStreamEventFlagItemModified
    let folder = kFSEventStreamEventFlagItemIsDir
    func matters(_ path: String, _ flags: Int) -> Bool {
        FolderEvent(path: path, flags: flags).matters(under: root)
    }
    #expect(matters("/p/.ferry/plan.md", file))
    #expect(matters("/p/.ferry/a/b/plan.markdown", file))
    #expect(!matters("/p/.ferry/plan.md.tmp", file))
    #expect(!matters("/p/.ferry/.git/index.md", file))
    #expect(!matters("/p/.ferry/.plan.md.swp", file))
    #expect(matters("/p/.ferry/plans", folder | kFSEventStreamEventFlagItemRenamed))
    #expect(!matters("/p/.ferry/plans", folder | kFSEventStreamEventFlagItemInodeMetaMod))
    #expect(!matters("/p/.ferry/.git", folder | kFSEventStreamEventFlagItemCreated))
    #expect(matters("/p/.ferry", kFSEventStreamEventFlagRootChanged))
    #expect(matters("/p/.ferry/.git", kFSEventStreamEventFlagMustScanSubDirs))
}

// MARK: - Watching

@Test(.timeLimit(.minutes(1)))
@MainActor
func aWatchedFolderReportsAddsEditsAndDeletes() async throws {
    let project = try TemporaryProject()
    let old = Date(timeIntervalSince1970: 1_700_000_000)
    try project.write("one", to: "one.md", modified: old)
    let watched = try WatchedProject(project)
    try await watched.wait { $0.paths == ["one.md"] }
    let one = try #require(watched.listing("one.md"))
    #expect(one.displayName == "one.md")
    #expect(one.modifiedAt == old)
    #expect(one.origin == .folder(id: watched.vendor.id, name: project.name, path: "one.md"))

    try project.write("two", to: "plans/two.md")
    try await watched.wait { $0.paths == ["one.md", "plans/two.md"] }
    #expect(watched.listing("plans/two.md")?.origin.subfolder == "plans")

    try project.write("one, edited", to: "one.md")
    try await watched.wait { $0.listing("one.md")?.contentHash == ContentHash(of: "one, edited") }
    let edited = try #require(watched.listing("one.md"))
    #expect(edited.id == one.id)
    #expect(edited.modifiedAt > old)
    #expect(try watched.registry.body(for: one.id).markdown == "one, edited")

    try FileManager.default.removeItem(at: project.folder.appending(path: "one.md"))
    try await watched.wait { $0.paths == ["plans/two.md"] }

    try await watched.settle()
    #expect(watched.events.map(kind) == ["added", "added", "changed", "removed"])
    #expect(try project.everything() == ["plans", "plans/two.md"])
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func anAtomicReplaceKeepsTheIDAndARenameDoesNot() async throws {
    let project = try TemporaryProject()
    try project.write("one", to: "one.md")
    let watched = try WatchedProject(project)
    try await watched.wait { $0.paths == ["one.md"] }
    let id = try #require(watched.listing("one.md")).id

    try project.write("aside", to: "one.md.tmp")
    #expect(rename(project.path("one.md.tmp"), project.path("one.md")) == 0)
    try await watched.wait { $0.listing("one.md")?.contentHash == ContentHash(of: "aside") }
    #expect(watched.listing("one.md")?.id == id)

    #expect(rename(project.path("one.md"), project.path("renamed.md")) == 0)
    try await watched.wait { $0.paths == ["renamed.md"] }
    let renamed = try #require(watched.listing("renamed.md"))
    #expect(renamed.id != id)
    #expect(renamed.contentHash == ContentHash(of: "aside"))
    try await watched.settle()
    #expect(watched.events.map(kind) == ["added", "changed", "removed", "added"])
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aFileWrittenInStepsIsNeverAnnouncedEmpty() async throws {
    let project = try TemporaryProject()
    let watched = try WatchedProject(project)
    try await watched.wait { $0.state != nil }
    #expect(FileManager.default.createFile(atPath: project.path("plan.md"), contents: nil))
    let handle = try FileHandle(forWritingTo: project.folder.appending(path: "plan.md"))
    var whole = ""
    for step in 0..<6 {
        let line = "line \(step)\n"
        whole += line
        try handle.write(contentsOf: Data(line.utf8))
        try handle.synchronize()
        try await Task.sleep(for: .milliseconds(100))
    }
    try handle.close()
    try await watched.wait { $0.listing("plan.md")?.contentHash == ContentHash(of: whole) }
    guard case .added(let first) = watched.events.first else {
        Issue.record("Expected an added document, got \(watched.events)")
        return
    }
    #expect(first.contentHash != ContentHash(of: ""))
    // A busy test machine can stretch a step past the quiet time, which is an edit and not a second document.
    #expect(watched.events.dropFirst().allSatisfy { kind($0) == "changed" })
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aFolderMovedInIsFoundAndAHiddenOneIsNot() async throws {
    let project = try TemporaryProject()
    let outside = try TemporaryProject()
    try outside.write("moved", to: "batch/deep/moved.md")
    try outside.write("no", to: "quiet/no.md")
    let watched = try WatchedProject(project)
    try await watched.wait { $0.state != nil }
    #expect(rename(outside.path("quiet"), project.path(".quiet")) == 0)
    #expect(rename(outside.path("batch"), project.path("batch")) == 0)
    try await watched.wait { $0.paths == ["batch/deep/moved.md"] }
    #expect(rename(project.path("batch"), project.path(".batch")) == 0)
    try await watched.wait { $0.paths.isEmpty }
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aDeletedFolderIsUnavailableUntilItIsMadeAgain() async throws {
    let project = try TemporaryProject()
    try project.write("one", to: "one.md")
    let watched = try WatchedProject(project)
    try await watched.wait { $0.paths == ["one.md"] }
    let id = try #require(watched.listing("one.md")).id

    try FileManager.default.removeItem(at: project.folder)
    try await watched.wait { $0.state == .unavailable }
    #expect(watched.paths.isEmpty)
    #expect(watched.events.last == .removed(id: id))
    #expect(throws: VendedFileError.notVended) { try watched.registry.body(for: id) }

    try project.write("again", to: "one.md")
    try await watched.wait { $0.listing("one.md")?.contentHash == ContentHash(of: "again") }
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aMovedProjectIsFollowedAndRenamed() async throws {
    let project = try TemporaryProject()
    try project.write("one", to: "one.md")
    let watched = try WatchedProject(project)
    try await watched.wait { $0.paths == ["one.md"] }
    let id = try #require(watched.listing("one.md")).id
    let saved = watched.bookmark.data

    let moved = project.base.appending(path: "Renamed", directoryHint: .isDirectory)
    try FileManager.default.moveItem(at: project.project, to: moved)
    try await watched.wait { $0.listing("one.md")?.origin == .folder(id: $0.vendor.id, name: "Renamed", path: "one.md") }
    #expect(watched.listing("one.md")?.id == id)
    #expect(watched.bookmark.data != saved)

    try Data("after the move".utf8).write(to: moved.appending(path: ".ferry/two.md"))
    try await watched.wait { $0.paths == ["one.md", "two.md"] }
    #expect(try watched.registry.body(for: id).markdown == "one")
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aBookmarkThatLeadsNowhereIsUnavailable() async throws {
    let missing = URL.temporaryDirectory.appending(path: "MarkdownFerry-\(UUID().uuidString)").path
    let watcher = FolderWatcher(bookmark: FolderBookmark(data: Data("nonsense".utf8)), lastKnownPath: missing)
    var states = watcher.states.makeAsyncIterator()
    #expect(await states.next() == .unavailable)
    watcher.cancel()
    #expect(await states.next() == nil)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aWatcherReleasesAndEndsItsStates() async throws {
    let project = try TemporaryProject()
    weak var weakWatcher: FolderWatcher?
    let states: AsyncStream<FolderState>
    do {
        let watcher = FolderWatcher(bookmark: try FolderBookmark(url: project.folder), lastKnownPath: project.folder.path)
        weakWatcher = watcher
        states = watcher.states
    }
    #expect(weakWatcher == nil)
    for await _ in states {}
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func stoppingRemovesTheFolderAndLeavesDroppedFiles() async throws {
    let project = try TemporaryProject()
    try project.write("one", to: "one.md")
    let watched = try WatchedProject(project)
    let dropped = try watched.registry.add(
        displayName: "Dropped.md",
        locationHint: "Docs",
        source: ScriptedFileSource(markdown: "dropped", modifiedAt: .now)
    )
    try await watched.wait { $0.paths == ["one.md"] }
    watched.vendor.removeAll()
    #expect(watched.registry.listings().map(\.id) == [dropped])
}

// MARK: - Support

private func scan(_ scanner: inout FolderScanner, _ folder: URL, now: Date = Date()) throws -> FolderScanner.Scan {
    let result = scanner.scan(folder, now: now)
    return try #require(result)
}

private func kind(_ event: VendedDocumentEvent) -> String {
    switch event {
    case .added: "added"
    case .changed: "changed"
    case .removed: "removed"
    }
}

/// A project with a `.ferry` folder, deleted when the test lets go of it.
private final class TemporaryProject {
    let base: URL
    let name = "Kestrel"
    var project: URL { base.appending(path: name, directoryHint: .isDirectory) }
    var folder: URL { project.appending(path: ".ferry", directoryHint: .isDirectory) }

    init() throws {
        base = URL.temporaryDirectory.appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    func path(_ relative: String) -> String {
        folder.appending(path: relative).path
    }

    func write(_ text: String, to relative: String, modified: Date? = nil) throws {
        let file = folder.appending(path: relative)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
        }
    }

    func everything() throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted()
    }
}

/// A watcher, its vendor, and a registry whose events are recorded.
@MainActor
private final class WatchedProject {
    let registry = VendedDocumentRegistry()
    let vendor: FolderVendor
    let bookmark: FolderBookmark
    private(set) var state: FolderState?
    private(set) var events: [VendedDocumentEvent] = []
    private let watcher: FolderWatcher

    init(_ project: TemporaryProject) throws {
        vendor = FolderVendor(id: WatchedFolderID(), registry: registry)
        bookmark = try FolderBookmark(url: project.folder)
        watcher = FolderWatcher(bookmark: bookmark, lastKnownPath: project.folder.path)
        let states = watcher.states
        Task { [weak self] in
            for await state in states {
                self?.apply(state)
            }
        }
        let stream = registry.events
        Task { [weak self] in
            for await event in stream {
                self?.events.append(event)
            }
        }
    }

    private func apply(_ state: FolderState) {
        self.state = state
        vendor.apply(state, from: watcher)
    }

    var paths: [String] {
        registry.listings().compactMap { listing in
            guard case .folder(_, _, let path) = listing.origin else { return nil }
            return path
        }.sorted()
    }

    func listing(_ path: String) -> DocumentListing? {
        registry.listings().first { listing in
            guard case .folder(_, _, path) = listing.origin else { return false }
            return true
        }
    }

    func wait(for condition: (WatchedProject) -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(self) {
            guard ContinuousClock.now < deadline else { throw TimedOut() }
            try await Task.sleep(for: TestTiming.poll)
        }
    }

    /// Longer than the watcher's quiet and settle times, so a stray extra event would have arrived.
    func settle() async throws {
        try await Task.sleep(for: .seconds(1))
    }
}

#endif
