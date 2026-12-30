import FerryKit
import Foundation
import Testing
@testable import MarkdownFerryServer

private func review(_ note: String) -> Review {
    Review(
        id: ReviewID(),
        documentName: "PLAN.md",
        macName: "Office Mac",
        contentHash: ContentHash(of: "text"),
        createdAt: Date(timeIntervalSince1970: 1_798_000_000),
        items: [ReviewItem(note: note)]
    )
}

/// A folder named Reviews inside a temporary folder, deleted when the test lets go of it.
private final class TestFolder {
    let parent = URL.temporaryDirectory.appending(path: "ferry-folder-\(UUID().uuidString)", directoryHint: .isDirectory)
    var reviews: URL { parent.appending(path: "Reviews", directoryHint: .isDirectory) }

    init() throws {
        try FileManager.default.createDirectory(at: reviews, withIntermediateDirectories: true)
    }

    isolated deinit {
        try? FileManager.default.removeItem(at: parent)
    }
}

@Test
@MainActor
func withNoFolderAReviewIsTurnedAwayAndNotKept() async throws {
    let reviews = ServerReviews(folder: ServerReviewsFolder(store: nil))
    var refused: [String] = []
    reviews.onRefusal = { refused.append($0) }
    #expect(reviews.folder.state == .notChosen)
    #expect(await reviews.receive(review("one"), from: "iPhone") == .noFolder)
    #expect(reviews.received.isEmpty)
    #expect(refused == ["iPhone"])
    #expect(reviews.refusalCount == 1)
    #expect(reviews.status?.contains("iPhone") == true)

    let test = try TestFolder()
    await reviews.choose(test.reviews)
    #expect(reviews.status == nil)
    #expect(try FileManager.default.contentsOfDirectory(atPath: test.reviews.path).isEmpty)
    #expect(await reviews.receive(review("two"), from: "iPhone") == .saved)
    #expect(try FileManager.default.contentsOfDirectory(atPath: test.reviews.path).count == 1)
    #expect(reviews.refusalCount == 1)
}

@Test
@MainActor
func theReviewsFolderIsRememberedAndFollowed() async throws {
    let saved = try TestDefaults()
    let test = try TestFolder()
    #expect(await ServerReviewsFolder(store: saved.reviewsFolder).choose(test.reviews))

    let second = ServerReviewsFolder(store: saved.reviewsFolder)
    let path = VendedFileRules.identity(of: test.reviews)
    #expect(second.state == .available(name: "Reviews", path: path))
    #expect(await second.locate() != nil)
    #expect(second.state == .available(name: "Reviews", path: path))

    let before = try #require(saved.reviewsFolder.load())
    let moved = test.parent.appending(path: "Moved", directoryHint: .isDirectory)
    try FileManager.default.moveItem(at: test.reviews, to: moved)
    #expect(await second.locate()?.directory.lastPathComponent == "Moved")
    let after = try #require(saved.reviewsFolder.load())
    #expect(after.name == "Moved")
    #expect(after.path == VendedFileRules.identity(of: moved))
    #expect(after.bookmark != before.bookmark)
}

@Test
@MainActor
func aReviewsFolderThatIsGoneIsUnavailableUntilAnotherIsChosen() async throws {
    let saved = try TestDefaults()
    let test = try TestFolder()
    let reviews = ServerReviews(folder: ServerReviewsFolder(store: saved.reviewsFolder))
    await reviews.choose(test.reviews)
    let path = VendedFileRules.identity(of: test.reviews)
    try FileManager.default.removeItem(at: test.reviews)
    #expect(await reviews.receive(review("one"), from: "iPad") == .noFolder)
    #expect(reviews.folder.state == .unavailable(name: "Reviews", path: path))
    #expect(!FileManager.default.fileExists(atPath: test.reviews.path))
    #expect(saved.reviewsFolder.load() != nil)

    await reviews.choose(test.parent)
    #expect(await reviews.receive(review("one"), from: "iPad") == .saved)
}

@Test
@MainActor
func aFolderThatCannotBeWrittenIsNotChosen() async throws {
    let test = try TestFolder()
    let locked = test.parent.appending(path: "Locked", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o500])
    let reviews = ServerReviews(folder: ServerReviewsFolder(store: nil))
    await reviews.choose(test.reviews)
    let before = reviews.folder.state
    await reviews.choose(locked)
    #expect(reviews.folder.state == before)
    #expect(reviews.status?.contains("Locked") == true)
}

@Test
@MainActor
func aRowKeepsWorkingAfterTheFolderChanges() async throws {
    let first = try TestFolder()
    let second = try TestFolder()
    let reviews = ServerReviews(folder: ServerReviewsFolder(store: nil), downloads: second.parent)
    await reviews.choose(first.reviews)
    #expect(await reviews.receive(review("one"), from: "iPhone") == .saved)
    await reviews.choose(second.reviews)
    let row = try #require(reviews.received.first)
    await reviews.saveToDownloads(row)
    #expect(FileManager.default.fileExists(atPath: second.parent.appending(path: row.fileName).path))
}

@Test
@MainActor
func serverReviewsFolderReleases() async throws {
    let test = try TestFolder()
    weak var weakFolder: ServerReviewsFolder?
    do {
        let folder = ServerReviewsFolder(store: nil)
        weakFolder = folder
        #expect(await folder.choose(test.reviews))
        folder.check()
    }
    try await eventually { weakFolder == nil }
}
