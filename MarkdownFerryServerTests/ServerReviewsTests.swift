import CoreTransferable
import FerryKit
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import MarkdownFerryServer

private func review(_ note: String, id: ReviewID = ReviewID()) -> Review {
    Review(
        id: id,
        documentName: "PLAN.md",
        macName: "Office Mac",
        contentHash: ContentHash(of: "text"),
        createdAt: Date(timeIntervalSince1970: 1_798_000_000),
        items: [ReviewItem(note: note)]
    )
}

/// Reviews and Downloads folders inside one temporary folder.
@MainActor
private func withReviews(_ body: (ServerReviews, URL) async throws -> Void) async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "ferry-server-\(UUID().uuidString)")
    let downloads = root.appending(path: "Downloads")
    try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appending(path: "Reviews", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    let reviews = ServerReviews(folder: ServerReviewsFolder(store: nil), downloads: downloads)
    await reviews.choose(directory)
    try await body(reviews, downloads)
}

@Test
@MainActor
func aReceivedReviewIsSavedThenListedNewestFirst() async throws {
    try await withReviews { reviews, _ in
        var arrived: [String] = []
        reviews.onArrival = { arrived.append($0.deviceName) }
        let first = review("one")
        #expect(await reviews.receive(first, from: "iPhone") == .saved)
        #expect(await reviews.receive(review("two"), from: "iPad") == .saved)
        #expect(reviews.received.map(\.deviceName) == ["iPad", "iPhone"])
        #expect(arrived == ["iPhone", "iPad"])
        let row = try #require(reviews.received.last)
        #expect(row.documentName == "PLAN.md")
        #expect(row.fileName == "PLAN review \(first.id.short).md")
        #expect(try String(contentsOf: row.file, encoding: .utf8) == ReviewMarkdown.text(for: first))
        // A retry is the same row, and the newest one.
        #expect(await reviews.receive(first, from: "iPhone") == .saved)
        #expect(reviews.received.map(\.deviceName) == ["iPhone", "iPad"])
    }
}

@Test
@MainActor
func aReviewThatCannotBeWrittenIsNotListed() async throws {
    try await withReviews { reviews, _ in
        let path = try #require(await reviews.folder.locate()).directory.path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
        #expect(await reviews.receive(review("one"), from: "iPhone") == .notSaved)
        #expect(reviews.received.isEmpty)
        #expect(reviews.status != nil)
        #expect(reviews.refusalCount == 0)
    }
}

@Test
@MainActor
func savingToDownloadsCopiesAndRemovingKeepsTheFile() async throws {
    try await withReviews { reviews, downloads in
        _ = await reviews.receive(review("one"), from: "iPhone")
        let row = try #require(reviews.received.first)
        await reviews.saveToDownloads(row)
        let copy = downloads.appending(path: row.fileName)
        #expect(try Data(contentsOf: copy) == Data(contentsOf: row.file))
        reviews.remove(row.id)
        #expect(reviews.received.isEmpty)
        #expect(reviews.isAvailable(row))
        try FileManager.default.removeItem(at: row.file)
        #expect(!reviews.isAvailable(row))
        #expect(reviews.status?.contains("no longer") == true)
    }
}

/// What Finder asks for: a markdown file with the review's name. A path is offered too, for Terminal.
@Test
@MainActor
func aDraggedReviewIsAMarkdownFile() async throws {
    try await withReviews { reviews, _ in
        _ = await reviews.receive(review("dragged"), from: "iPhone")
        let row = try #require(reviews.received.first)
        let dragged = row.dragged
        let provider = NSItemProvider()
        provider.register(dragged)
        #expect(provider.registeredTypeIdentifiers.first == UTType.markdown.identifier)
        #expect(provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier))
        let (name, text) = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(String, String), any Error>) in
            _ = provider.loadFileRepresentation(for: .markdown) { url, _, error in
                continuation.resume(with: Result {
                    let url = try url ?? { throw error ?? CocoaError(.fileNoSuchFile) }()
                    return (url.lastPathComponent, try String(contentsOf: url, encoding: .utf8))
                })
            }
        }
        #expect(name == row.fileName)
        #expect(text.contains("dragged"))
        #expect(FileManager.default.fileExists(atPath: row.file.path))
    }
}

@Test
@MainActor
func serverReviewsRelease() async throws {
    weak var weakReviews: ServerReviews?
    try await withReviews { reviews, _ in
        weakReviews = reviews
        _ = await reviews.receive(review("one"), from: "iPhone")
    }
    #expect(weakReviews == nil)
}
