import Foundation
import Testing
@testable import FerryKit

private let version = ContentHash(of: "the document")
private let created = Date(timeIntervalSince1970: 1_798_000_000)
private let reviewID = ReviewID(rawValue: UUID(uuidString: "3F2A9C10-0000-4000-8000-000000000001")!)

private func itemID(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-4000-8000-00000000000\(number)")!
}

private func review(
    _ items: [ReviewItem],
    documentName: String = "PLAN.md",
    macName: String? = "Office Mac"
) -> Review {
    Review(
        id: reviewID,
        documentName: documentName,
        macName: macName,
        contentHash: version,
        createdAt: created,
        items: items
    )
}

@Test func reviewMarkdownListsItemsInOrder() {
    let text = ReviewMarkdown.text(for: review([
        ReviewItem(id: itemID(1), quotes: [.prose("First line\n\nSecond line")], note: "Say why.", contentHash: version),
        ReviewItem(id: itemID(2), quotes: [.code("let value = 1", language: "swift")], contentHash: version),
        ReviewItem(id: itemID(3), note: "  Add a test plan.\n"),
    ]))
    #expect(text == """
    ---
    review: 3f2a9c10-0000-4000-8000-000000000001
    document: "PLAN.md"
    mac: "Office Mac"
    version: \(version.hex)
    created: 2026-12-23T04:26:40Z
    items: 3
    ---

    <!-- item 1: 00000000-0000-4000-8000-000000000001 -->

    > First line
    >
    > Second line

    Say why.

    <!-- item 2: 00000000-0000-4000-8000-000000000002 -->

    ```swift
    let value = 1
    ```

    <!-- item 3: 00000000-0000-4000-8000-000000000003 -->

    Add a test plan.

    """)
}

@Test func aLocalReviewNamesNoMac() {
    let text = ReviewMarkdown.text(for: review([ReviewItem(note: "Fine.")], macName: nil))
    #expect(!text.contains("mac:"))
}

@Test func aQuoteFromAnEarlierVersionSaysSo() {
    let earlier = ContentHash(of: "before the reload")
    let text = ReviewMarkdown.text(for: review([
        ReviewItem(id: itemID(1), quotes: [.prose("Old")], contentHash: earlier),
        ReviewItem(id: itemID(2), quotes: [.prose("New")], contentHash: version),
    ]))
    #expect(text.contains("<!-- item 1: \(itemID(1).uuidString.lowercased()), from version \(earlier.hex) -->"))
    #expect(text.contains("<!-- item 2: \(itemID(2).uuidString.lowercased()) -->"))
}

@Test func codeCannotCloseItsOwnFence() {
    let text = ReviewMarkdown.text(for: review([
        ReviewItem(quotes: [.code("```swift\nlet a = 1\n```", language: "markdown")]),
        ReviewItem(quotes: [.code("plain", language: nil)]),
        ReviewItem(quotes: [.code("odd", language: "a`b c")]),
    ]))
    #expect(text.contains("````markdown\n```swift\nlet a = 1\n```\n````"))
    #expect(text.contains("```\nplain\n```"))
    #expect(text.contains("```\nodd\n```"))
}

@Test func frontMatterNamesStayOnOneLine() {
    let text = ReviewMarkdown.text(for: review(
        [ReviewItem(note: "x")],
        documentName: "a\"b\\c\nreview: fake",
        macName: "Mac\r\n---"
    ))
    #expect(text.contains(#"document: "a\"b\\c review: fake""#))
    #expect(text.components(separatedBy: "\n").filter { $0 == "---" }.count == 2)
}

@Test func fileNamesStayInsideTheFolder() {
    #expect(ReviewFileName.name(for: review([])) == "PLAN review 3f2a9c10.md")
    #expect(ReviewFileName.name(for: review([], documentName: "Notes.markdown")) == "Notes review 3f2a9c10.md")
    #expect(ReviewFileName.name(for: review([], documentName: "todo.txt")) == "todo.txt review 3f2a9c10.md")
    #expect(ReviewFileName.name(for: review([], documentName: "../../etc/passwd")) == "-..-etc-passwd review 3f2a9c10.md")
    #expect(ReviewFileName.name(for: review([], documentName: ".md")) == "Document review 3f2a9c10.md")
    let long = ReviewFileName.name(for: review([], documentName: String(repeating: "🚢", count: 300)))
    #expect(long.utf8.count <= 255)
    #expect(long.hasSuffix(" review 3f2a9c10.md"))
    #expect(ReviewFileName.longName(for: review([], documentName: String(repeating: "a", count: 300))).utf8.count <= 255)
}

@Test func quotesAreTrimmedAndBlankOnesDropped() {
    var draft = ReviewDraft()
    let blank = draft.clip([.prose(" \n "), .code("\n", language: "swift")], contentHash: version)
    #expect(!blank)
    #expect(draft.items.isEmpty)
    #expect(draft.createdAt == nil)
    let kept = draft.clip([.prose("\n text \n"), .code("\n    indented\n", language: nil)], contentHash: version)
    #expect(kept)
    #expect(draft.items.first?.quotes == [.prose("text"), .code("    indented", language: nil)])
}

@Test func draftKeepsTheOrderAddedUntilMoved() throws {
    var draft = ReviewDraft()
    for text in ["a", "b", "c", "d"] {
        draft.clip([.prose(text)], contentHash: version)
    }
    func texts() -> [String] { draft.items.map { $0.quotes[0].text } }
    #expect(texts() == ["a", "b", "c", "d"])
    draft.move(fromOffsets: [0], toOffset: 3)
    #expect(texts() == ["b", "c", "a", "d"])
    draft.move(fromOffsets: [3], toOffset: 0)
    #expect(texts() == ["d", "b", "c", "a"])
    draft.move(fromOffsets: [0, 2], toOffset: 4)
    #expect(texts() == ["b", "a", "d", "c"])
    draft.move(fromOffsets: [1], toOffset: 1)
    #expect(texts() == ["b", "a", "d", "c"])
    draft.remove([try #require(draft.items.first?.id)])
    #expect(texts() == ["a", "d", "c"])
}

@Test func anEmptiedDraftStartsANewReview() {
    var draft = ReviewDraft()
    let first = draft.id
    let note = draft.addNote(now: created)
    #expect(draft.createdAt == created)
    draft.setNote("Hello", for: note)
    #expect(draft.note(for: note) == "Hello")
    #expect(draft.id == first)
    draft.remove([note])
    #expect(draft.id != first)
    #expect(draft.createdAt == nil)
}

@Test func blankNotesAreNotSent() {
    var draft = ReviewDraft()
    let note = draft.addNote()
    draft.setNote("  \n", for: note)
    #expect(draft.review(documentName: "PLAN.md", macName: nil, contentHash: version) == nil)
    draft.clip([.prose("kept")], contentHash: version)
    #expect(draft.review(documentName: "PLAN.md", macName: nil, contentHash: version)?.items.count == 1)
    draft.removeBlankNotes()
    #expect(draft.items.count == 1)
}

@Test func finishingKeepsWhatChangedDuringTheSend() throws {
    var draft = ReviewDraft()
    draft.clip([.prose("sent")], contentHash: version)
    draft.clip([.prose("edited")], contentHash: version)
    let sent = try #require(draft.review(documentName: "PLAN.md", macName: "Mac", contentHash: version))
    draft.setNote("one more thing", for: draft.items[1].id)
    draft.clip([.prose("late")], contentHash: version)
    draft.finish(sent)
    #expect(draft.items.map { $0.quotes[0].text } == ["edited", "late"])
    #expect(draft.id != sent.id)
    let rest = try #require(draft.review(documentName: "PLAN.md", macName: "Mac", contentHash: version))
    draft.finish(rest)
    #expect(draft.items.isEmpty)
}

@Test func codeBlocksKnowTheirFenceTag() {
    func tag(_ markdown: String) -> String? {
        RenderedMarkdown(markdown: markdown).content.runs.compactMap { $0[RenderedCodeBlockAttribute.self] }.first?.fenceTag
    }
    #expect(tag("```js\nlet a\n```") == "javascript")
    #expect(tag("```toml\na = 1\n```") == "toml")
    #expect(tag("```mermaid\nflowchart LR\n```") == "mermaid")
    #expect(tag("```\nplain\n```") == nil)
}

#if os(macOS)
@Test func aReviewIsSavedAndARetryReplacesIt() async throws {
    try await withTemporaryDirectory { parent in
        let folder = ReviewFolder(directory: parent)
        let first = review([ReviewItem(note: "one")])
        let url = try await folder.save(first)
        #expect(url.lastPathComponent == "PLAN review 3f2a9c10.md")
        #expect(try String(contentsOf: url, encoding: .utf8) == ReviewMarkdown.text(for: first))
        let retry = review([ReviewItem(note: "two")])
        #expect(try await folder.save(retry) == url)
        #expect(try String(contentsOf: url, encoding: .utf8) == ReviewMarkdown.text(for: retry))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.directory.path).count == 1)
    }
}

@Test func anotherFileWithTheSameNameIsNotReplaced() async throws {
    try await withTemporaryDirectory { parent in
        let folder = ReviewFolder(directory: parent)
        let taken = parent.appending(path: "PLAN review 3f2a9c10.md")
        try Data("mine".utf8).write(to: taken)
        let url = try await folder.save(review([ReviewItem(note: "one")]))
        #expect(url.lastPathComponent == "PLAN review \(reviewID).md")
        #expect(try String(contentsOf: taken, encoding: .utf8) == "mine")
    }
}

@Test func copyingAReviewNeverReplacesAFile() async throws {
    try await withTemporaryDirectory { parent in
        let reviews = parent.appending(path: "Reviews")
        try FileManager.default.createDirectory(at: reviews, withIntermediateDirectories: false)
        let url = try await ReviewFolder(directory: reviews).save(review([ReviewItem(note: "x")]))
        let first = try await ReviewFolder.copy(url, into: parent)
        let second = try await ReviewFolder.copy(url, into: parent)
        #expect(first.lastPathComponent == "PLAN review 3f2a9c10.md")
        #expect(second.lastPathComponent == "PLAN review 3f2a9c10 2.md")
        try FileManager.default.removeItem(at: url)
        await #expect(throws: ReviewFileError.missing) {
            try await ReviewFolder.copy(url, into: parent)
        }
    }
}

@Test func aMissingFolderIsAnErrorAndIsNotMade() async throws {
    try await withTemporaryDirectory { parent in
        let missing = parent.appending(path: "Reviews")
        await #expect(throws: ReviewFileError.noFolder) {
            try await ReviewFolder(directory: missing).save(review([ReviewItem(note: "x")]))
        }
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }
}

@Test func aFolderThatCannotBeWrittenIsAnError() async throws {
    try await withTemporaryDirectory { parent in
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: parent.path)
        await #expect(throws: ReviewFileError.notWritten) {
            try await ReviewFolder(directory: parent).save(review([ReviewItem(note: "x")]))
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: parent.path)
    }
}

/// The bookmark follows the folder, and stops at the Trash or a folder that is gone.
@Test func aReviewsFolderIsOpenedFromItsBookmark() async throws {
    try await withTemporaryDirectory { parent in
        let chosen = parent.appending(path: "Reviews", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: false)
        let saved = try FolderBookmark(url: chosen, access: .readWrite).data

        let moved = parent.appending(path: "Moved", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: chosen, to: moved)
        let bookmark = FolderBookmark(data: saved, access: .readWrite)
        let access = try #require(bookmark.open())
        #expect(access.url.lastPathComponent == "Moved")
        let file = try await ReviewFolder(access).save(review([ReviewItem(note: "x")]))
        #expect(FileManager.default.fileExists(atPath: moved.appending(path: file.lastPathComponent).path))

        let trash = parent.appending(path: ".Trash", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: false)
        try FileManager.default.moveItem(at: moved, to: trash.appending(path: "Moved"))
        #expect(bookmark.open() == nil)
        try FileManager.default.removeItem(at: trash)
        #expect(bookmark.open() == nil)
    }
}

private func withTemporaryDirectory(_ body: (URL) async throws -> Void) async throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "ferry-review-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: url) }
    try await body(url)
}
#endif
