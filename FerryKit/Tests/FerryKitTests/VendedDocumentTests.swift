import Foundation
import Synchronization
import Testing
@testable import FerryKit

@Test
@MainActor
func registryReadsFreshBytesAndKeepsTheSameID() throws {
    let registry = VendedDocumentRegistry()
    let source = ScriptedFileSource(markdown: "hello", modifiedAt: fixedDate)
    let id = try registry.add(displayName: "Hello.md", locationHint: "Docs", source: source)

    let first = try registry.body(for: id)
    #expect(first.markdown == "hello")
    #expect(first.contentHash == ContentHash(of: "hello"))
    #expect(registry.listings() == [
        DocumentListing(id: id, displayName: "Hello.md", contentHash: ContentHash(of: "hello"), modifiedAt: fixedDate),
    ])

    let editedAt = Date(timeIntervalSince1970: 1_700_000_100)
    source.set(markdown: "edited", modifiedAt: editedAt, notify: false)
    let second = try registry.body(for: id)
    #expect(second.id == id)
    #expect(second.markdown == "edited")
    #expect(second.contentHash == ContentHash(of: "edited"))
    #expect(registry.listings().map(\.contentHash) == [ContentHash(of: "edited")])
    #expect(registry.listings().map(\.modifiedAt) == [editedAt])
    #expect(registry.documents == [VendedDocument(id: id, displayName: "Hello.md", locationHint: "Docs")])
}

@Test
@MainActor
func registryNotifiesWhenTheHashChanges() async throws {
    let registry = VendedDocumentRegistry()
    let source = ScriptedFileSource(markdown: "hello", modifiedAt: fixedDate)
    let id = try registry.add(displayName: "Hello.md", locationHint: "Docs", source: source)
    let log = EventLog(registry)
    await nextTurns(2)

    let added = DocumentListing(
        id: id,
        displayName: "Hello.md",
        contentHash: ContentHash(of: "hello"),
        modifiedAt: fixedDate
    )
    source.set(markdown: "hello", modifiedAt: Date(timeIntervalSince1970: 1_700_000_050), notify: true)
    await nextTurns(4)
    #expect(log.events == [.added(added)])

    let editedAt = Date(timeIntervalSince1970: 1_700_000_100)
    let changed = DocumentListing(
        id: id,
        displayName: "Hello.md",
        contentHash: ContentHash(of: "edited"),
        modifiedAt: editedAt
    )
    source.set(markdown: "edited", modifiedAt: editedAt, notify: true)
    await nextTurns(4)
    #expect(log.events == [
        .added(added),
        .changed(changed),
    ])

    #expect(registry.remove(id))
    await nextTurns(2)
    #expect(log.events == [
        .added(added),
        .changed(changed),
        .removed(id: id),
    ])
    #expect(registry.documents.isEmpty)
    #expect(throws: VendedFileError.notVended) {
        try registry.body(for: id)
    }
    #expect(registry.remove(id) == false)
}

@Test
@MainActor
func unreadableListKeepsTheLastHashAndABadFileIsNotAdded() throws {
    let registry = VendedDocumentRegistry()
    let source = ScriptedFileSource(markdown: "hello", modifiedAt: fixedDate)
    let id = try registry.add(displayName: "Hello.md", locationHint: "Docs", source: source)
    source.fail(.unreadable)
    #expect(registry.listings() == [
        DocumentListing(id: id, displayName: "Hello.md", contentHash: ContentHash(of: "hello"), modifiedAt: fixedDate),
    ])
    #expect(throws: VendedFileError.unreadable) {
        try registry.body(for: id)
    }

    let broken = ScriptedFileSource(markdown: "nope", modifiedAt: fixedDate)
    broken.fail(.notUTF8)
    #expect(throws: VendedFileError.notUTF8) {
        try registry.add(displayName: "Bad.md", locationHint: "Docs", source: broken)
    }
    #expect(registry.documents.map(\.id) == [id])
}

@Test
@MainActor
func registrySaysWhenAViewerLooks() throws {
    let registry = VendedDocumentRegistry()
    var looks = 0
    registry.onLook = { looks += 1 }
    let source = ScriptedFileSource(markdown: "hello", modifiedAt: fixedDate)
    let id = try registry.add(displayName: "Hello.md", locationHint: "Docs", source: source)
    _ = registry.listings()
    #expect(looks == 1)
    _ = try registry.body(for: id)
    #expect(looks == 1)
    source.fail(.unreadable)
    #expect(throws: VendedFileError.unreadable) { try registry.body(for: id) }
    #expect(looks == 2)
}

@Test
@MainActor
func registryReleasesWhileAWatchIsActive() throws {
    weak var weakRegistry: VendedDocumentRegistry?
    do {
        let registry = VendedDocumentRegistry()
        weakRegistry = registry
        let source = ScriptedFileSource(markdown: "hello", modifiedAt: fixedDate)
        _ = try registry.add(displayName: "Hello.md", locationHint: "Docs", source: source)
    }
    #expect(weakRegistry == nil)
}

#if os(macOS)

@Test
@MainActor
func securityScopedSourceReleasesWhileWatching() throws {
    weak var weakSource: SecurityScopedFileSource?
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Notes.md")
    try Data("hello\n".utf8).write(to: url)
    do {
        let source = try SecurityScopedFileSource(url: url)
        weakSource = source
        _ = source.watch {}
    }
    #expect(weakSource == nil)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func securityScopedFileReadsFreshAndNoticesWrites() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Notes.md")
    try Data("hello\n".utf8).write(to: url)

    let source = try SecurityScopedFileSource(url: url)
    let hits = Mutex(0)
    let token = source.watch {
        hits.withLock { $0 += 1 }
    }
    defer { token.cancel() }

    #expect(try source.read().markdown == "hello\n")

    try Data("edited\n".utf8).write(to: url)
    try await waitUntil(hits, reach: 1)
    #expect(try source.read().markdown == "edited\n")

    let beforeReplace = hits.withLock { $0 }
    let replacement = directory.appending(path: "replacement.md")
    try Data("replaced\n".utf8).write(to: replacement)
    _ = try FileManager.default.replaceItemAt(url, withItemAt: replacement)
    try await waitUntil(hits, reach: beforeReplace + 1)
    #expect(try source.read().markdown == "replaced\n")
}

@Test
@MainActor
func securityScopedFileRejectsBytesThatAreNotUTF8() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appending(path: "Notes.md")
    try Data([0xFF, 0xFE, 0xFD]).write(to: url)
    let source = try SecurityScopedFileSource(url: url)
    #expect(throws: VendedFileError.notUTF8) {
        try source.read()
    }
}

private func makeTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "MarkdownFerry-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func waitUntil(_ hits: borrowing Mutex<Int>, reach expected: Int) async throws {
    let deadline = ContinuousClock.now.advanced(by: TestTiming.message)
    while true {
        if hits.withLock({ $0 }) >= expected {
            return
        }
        if ContinuousClock.now >= deadline {
            throw TimedOut()
        }
        try await Task.sleep(for: TestTiming.poll)
    }
}

#endif

private let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

@MainActor
private final class EventLog {
    private(set) var events: [VendedDocumentEvent] = []

    init(_ registry: VendedDocumentRegistry) {
        let stream = registry.events
        Task { @MainActor in
            for await event in stream {
                self.events.append(event)
            }
        }
    }
}

@MainActor
private func nextTurns(_ count: Int) async {
    for _ in 0..<count {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            Task { @MainActor in
                continuation.resume()
            }
        }
    }
}

final class ScriptedFileSource: VendedFileSource, @unchecked Sendable {
    private struct Snapshot {
        var markdown: String
        var modifiedAt: Date
        var failure: VendedFileError?
        var handler: (@Sendable () -> Void)?
    }

    private let state: Mutex<Snapshot>

    init(markdown: String, modifiedAt: Date) {
        state = Mutex(Snapshot(markdown: markdown, modifiedAt: modifiedAt, failure: nil, handler: nil))
    }

    func read() throws(VendedFileError) -> VendedFileContents {
        let snapshot = state.withLock { $0 }
        if let failure = snapshot.failure {
            throw failure
        }
        return VendedFileContents(markdown: snapshot.markdown, modifiedAt: snapshot.modifiedAt)
    }

    func watch(_ handler: @escaping @Sendable () -> Void) -> any VendedFileWatch {
        state.withLock { $0.handler = handler }
        return ScriptedWatch { [weak self] in
            self?.state.withLock { $0.handler = nil }
        }
    }

    func set(markdown: String, modifiedAt: Date, notify: Bool) {
        let handler = state.withLock { state -> (@Sendable () -> Void)? in
            state.markdown = markdown
            state.modifiedAt = modifiedAt
            state.failure = nil
            return notify ? state.handler : nil
        }
        handler?()
    }

    func fail(_ error: VendedFileError) {
        state.withLock { $0.failure = error }
    }
}

private final class ScriptedWatch: VendedFileWatch, @unchecked Sendable {
    private let onCancel: @Sendable () -> Void
    private let didCancel = Mutex(false)

    init(onCancel: @escaping @Sendable () -> Void) {
        self.onCancel = onCancel
    }

    func cancel() {
        let first = didCancel.withLock { flag -> Bool in
            if flag { return false }
            flag = true
            return true
        }
        if first {
            onCancel()
        }
    }

    deinit {
        cancel()
    }
}
