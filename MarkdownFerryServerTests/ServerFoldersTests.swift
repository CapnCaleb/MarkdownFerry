import AppKit
import FerryKit
import Foundation
import SwiftUI
import Testing
@testable import MarkdownFerryServer

@Test
@MainActor
func aWatchedFolderIsListedOnceAndStops() async throws {
    let project = try TestProject()
    try project.write("one", to: ".ferry/one.md")
    try project.write("two", to: ".ferry/plans/two.md")
    let registry = VendedDocumentRegistry()
    let folders = ServerFolders(registry: registry, store: nil)

    folders.watch([project.ferry])
    #expect(folders.status == "Watching Kestrel.")
    try await eventually { folders.folders.first?.phase == .watching(count: 2, skipped: []) }
    #expect(folders.folders.first?.name == "Kestrel")
    #expect(folders.folders.first?.path == VendedFileRules.identity(of: project.ferry))
    #expect(folders.folders.first?.summary == "2 documents")

    folders.watch([project.ferry])
    #expect(folders.folders.count == 1)
    #expect(folders.status == "Already watching Kestrel.")

    try Data([0xFF, 0xFE]).write(to: project.ferry.appending(path: "bad.md"))
    try await eventually { folders.folders.first?.phase == .watching(count: 2, skipped: ["bad.md"]) }
    #expect(folders.folders.first?.summary == "2 documents. Skipped, not UTF-8 text: bad.md")

    folders.stop(try #require(folders.folders.first).id)
    #expect(folders.folders.isEmpty)
    #expect(registry.documents.isEmpty)
    #expect(folders.status == "Stopped watching Kestrel.")
}

@Test
@MainActor
func watchedFoldersComeBackWithTheSameIDs() async throws {
    let saved = try TestDefaults()
    let project = try TestProject()
    try project.write("one", to: ".ferry/one.md")
    try project.write("two", to: "docs/two.md")
    var ids: [WatchedFolderID] = []
    do {
        let first = ServerFolders(registry: VendedDocumentRegistry(), store: saved.store)
        first.watch([project.ferry, project.folder.appending(path: "docs", directoryHint: .isDirectory)])
        try await eventually { first.folders.allSatisfy { $0.phase == .watching(count: 1, skipped: []) } }
        ids = first.folders.map(\.id)
        #expect(ids.count == 2)
    }

    let registry = VendedDocumentRegistry()
    let second = ServerFolders(registry: registry, store: saved.store)
    #expect(second.folders.map(\.id) == ids)
    #expect(second.folders.map(\.name) == ["Kestrel", "docs"])
    try await eventually { registry.documents.count == 2 }
    #expect(Set(registry.listings().map(\.origin)) == [
        .folder(id: ids[0], name: "Kestrel", path: "one.md"),
        .folder(id: ids[1], name: "docs", path: "two.md"),
    ])

    second.stop(ids[0])
    #expect(saved.store.load().map(\.id) == [ids[1]])
}

@Test
@MainActor
func aSavedFolderThatIsGoneIsUnavailableAndCanBeStopped() async throws {
    let saved = try TestDefaults()
    let id = WatchedFolderID()
    let path = "/tmp/MarkdownFerry-\(UUID().uuidString)/.ferry"
    saved.store.save([SavedFolder(id: id, bookmark: Data("nonsense".utf8), name: "Kestrel", path: path)])
    let folders = ServerFolders(registry: VendedDocumentRegistry(), store: saved.store)
    try await eventually { folders.folders.first?.phase == .unavailable }
    #expect(folders.folders.first?.name == "Kestrel")
    #expect(folders.folders.first?.path == path)
    folders.stop(id)
    #expect(folders.folders.isEmpty)
    #expect(saved.store.load().isEmpty)
}

@Test
@MainActor
func aDropSendsFilesAndFoldersWhereTheyBelong() async throws {
    let project = try TestProject()
    try project.write("one", to: ".ferry/one.md")
    try project.write("loose", to: "loose.md")
    let saved = try TestDefaults()
    let session = ServerSession(
        advertise: false,
        keys: ServerMemoryKeyStore(),
        installID: UUID(),
        savedFolders: saved.store,
        savedReviewsFolder: saved.reviewsFolder
    )
    let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: ServerWindowView(session: session))
    window.layoutIfNeeded()
    let drag = try FinderDrag([project.ferry, project.folder.appending(path: "loose.md")], onto: window)
    #expect(drag.drop())
    try await eventually {
        session.documents.documents.map(\.displayName) == ["loose.md"]
            && session.folders.folders.first?.phase == .watching(count: 1, skipped: [])
    }
    #expect(session.folders.folders.map(\.name) == ["Kestrel"])
    #expect(!session.receive([NSItemProvider(object: "text" as NSString)]))
}

@Test
@MainActor
func aPackageIsNotAFolderToWatch() throws {
    let project = try TestProject()
    try project.write("x", to: "Thing.app/Contents/readme.md")
    #expect(!VendedFileRules.isFolder(project.folder.appending(path: "Thing.app")))
    #expect(VendedFileRules.isFolder(project.ferry))
    #expect(!VendedFileRules.isFolder(project.folder.appending(path: "Thing.app/Contents/readme.md")))
}

@Test
@MainActor
func serverFoldersReleaseWhileWatching() async throws {
    let project = try TestProject()
    try project.write("one", to: ".ferry/one.md")
    weak var weakFolders: ServerFolders?
    do {
        let folders = ServerFolders(registry: VendedDocumentRegistry(), store: nil)
        weakFolders = folders
        folders.watch([project.ferry])
        try await eventually { folders.folders.first?.phase == .watching(count: 1, skipped: []) }
    }
    try await eventually { weakFolders == nil }
}

/// The pasteboard and calls a drag from Finder makes, without a mouse.
private final class FinderDrag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    let draggingDestinationWindow: NSWindow?
    let draggingLocation: NSPoint
    let draggingSourceOperationMask: NSDragOperation = [.copy, .generic, .link]
    let draggedImage: NSImage? = nil
    let draggingSource: Any? = nil
    let draggingSequenceNumber = 1
    let springLoadingHighlight = NSSpringLoadingHighlight.none
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop: Int
    var draggedImageLocation: NSPoint { draggingLocation }

    init(_ urls: [URL], onto window: NSWindow) throws {
        let content = try #require(window.contentView)
        draggingDestinationWindow = window
        draggingLocation = NSPoint(x: content.bounds.midX, y: content.bounds.midY)
        numberOfValidItemsForDrop = urls.count
        super.init()
        draggingPasteboard.clearContents()
        draggingPasteboard.writeObjects(urls.map { $0 as NSURL })
    }

    isolated deinit {
        draggingPasteboard.releaseGlobally()
    }

    /// Drops on the first view under the window that takes it.
    func drop() -> Bool {
        draggingDestinationWindow?.contentView.map(drop) ?? false
    }

    private func drop(on view: NSView) -> Bool {
        if !view.registeredDraggedTypes.isEmpty, view.draggingEntered(self) != [],
           view.prepareForDragOperation(self), view.performDragOperation(self) {
            return true
        }
        return view.subviews.contains(where: drop)
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options enumOpts: NSDraggingItemEnumerationOptions,
        for view: NSView?,
        classes classArray: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}

struct NeverHappened: Error {}

@MainActor
func eventually(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    while !condition() {
        guard ContinuousClock.now < deadline else { throw NeverHappened() }
        try await Task.sleep(for: .milliseconds(10))
    }
}

/// A project named Kestrel with a `.ferry` folder, deleted when the test lets go of it.
final class TestProject {
    private let base = URL.temporaryDirectory.appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
    var folder: URL { base.appending(path: "Kestrel", directoryHint: .isDirectory) }
    var ferry: URL { folder.appending(path: ".ferry", directoryHint: .isDirectory) }

    init() throws {
        try FileManager.default.createDirectory(at: ferry, withIntermediateDirectories: true)
    }

    func write(_ text: String, to path: String) throws {
        let file = folder.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    isolated deinit {
        try? FileManager.default.removeItem(at: base)
    }
}

/// Saved folders kept apart from the app's own, and deleted afterward.
final class TestDefaults {
    private let suite = "MarkdownFerryServerTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    var store: WatchedFolderStore { WatchedFolderStore(defaults: defaults) }
    var reviewsFolder: ReviewsFolderStore { ReviewsFolderStore(defaults: defaults) }

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: suite)
    }
}
