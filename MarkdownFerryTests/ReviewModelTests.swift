import CoreTransferable
import FerryKit
import Foundation
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import MarkdownFerry

private let document = ReviewedDocument(name: "PLAN.md", contentHash: ContentHash(of: "text"))

@MainActor
private func texts(_ model: ReviewModel) -> [String] {
    model.items.map { $0.quotes.first?.text ?? $0.note }
}

@Test
@MainActor
func clipsAndNotesKeepTheirOrderAndCanBeEdited() {
    let model = ReviewModel(channel: nil)
    model.clip([.prose("one")], from: document)
    model.clip([.code("two", language: "swift")], from: document)
    let note = model.addNote()
    model.setNote("three", for: note)
    #expect(texts(model) == ["one", "two", "three"])
    #expect(model.clipCount == 2)

    model.move(fromOffsets: [2], toOffset: 0)
    #expect(texts(model) == ["three", "one", "two"])
    model.remove(atOffsets: [1])
    #expect(texts(model) == ["three", "two"])
    #expect(model.note(for: note) == "three")

    _ = model.addNote()
    model.finishEditing()
    #expect(texts(model) == ["three", "two"])
    model.clip([.prose("  ")], from: document)
    #expect(model.clipCount == 2)
    model.discard()
    #expect(model.items.isEmpty)
    #expect(model.review(of: document) == nil)
}

@Test
@MainActor
func aSentReviewIsCleared() async {
    let channel = ReviewChannel()
    let model = ReviewModel(channel: channel)
    #expect(model.macName == "Office Mac")
    #expect(model.send(document) == nil)
    model.clip([.prose("one")], from: document)
    let sending = model.send(document)
    #expect(model.isSending)
    #expect(model.send(document) == nil)
    await sending?.value
    #expect(model.delivery == .sent)
    #expect(model.items.isEmpty)
    #expect(channel.sent.map(\.documentName) == ["PLAN.md"])
    #expect(channel.sent.first?.macName == "Office Mac")
    model.finishEditing()
    #expect(model.delivery == .idle)
}

@Test
@MainActor
func aFailedSendKeepsEverythingAndRetriesTheSameReview() async throws {
    let channel = ReviewChannel()
    channel.failure = .connectionFailed
    let model = ReviewModel(channel: channel)
    model.clip([.prose("one")], from: document)
    let note = model.addNote()
    model.setNote("two", for: note)
    await model.send(document)?.value
    guard case .failed(let message) = model.delivery else {
        Issue.record("Expected a failure, got \(model.delivery)")
        return
    }
    #expect(message.contains("Office Mac"))
    #expect(texts(model) == ["one", "two"])

    channel.failure = nil
    await model.send(document)?.value
    #expect(model.delivery == .sent)
    #expect(channel.attempts.count == 2)
    #expect(channel.attempts[0].id == channel.attempts[1].id)
}

@Test
@MainActor
func aMacWithNoReviewsFolderIsNamedAndNothingIsLost() async {
    let channel = ReviewChannel()
    channel.failure = .noReviewsFolder
    let model = ReviewModel(channel: channel)
    model.clip([.prose("one")], from: document)
    await model.send(document)?.value
    #expect(model.delivery == .failed("Choose a reviews folder on Office Mac, then send again."))
    #expect(texts(model) == ["one"])
    channel.failure = nil
    await model.send(document)?.value
    #expect(model.delivery == .sent)
}

/// Typing leaves one trailing button, Done. Ending it brings Edit and Share back.
@Test
@MainActor
func typingANoteLeavesOnlyDoneInTheBar() async throws {
    let model = ReviewModel(channel: nil)
    model.setNote("one", for: model.addNote())
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(rootView: ReviewView(model: model, document: document))
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    func trailing() -> Int {
        firstSubview(of: UINavigationBar.self, in: window)?.topItem?.trailingItemGroups.flatMap(\.barButtonItems).count ?? 0
    }
    try await until { trailing() == 2 && firstSubview(of: UITextView.self, in: window) != nil }
    let field = try #require(firstSubview(of: UITextView.self, in: window))
    #expect(field.becomeFirstResponder())
    try await until { trailing() == 1 }
    field.resignFirstResponder()
    try await until { trailing() == 2 }
}

@MainActor
private func until(_ condition: () -> Bool) async throws {
    struct NeverHappened: Error {}
    let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    while !condition() {
        guard ContinuousClock.now < deadline else { throw NeverHappened() }
        try await Task.sleep(for: .milliseconds(20))
    }
}

@Test
@MainActor
func aClipMadeDuringTheSendIsKept() async {
    let model = ReviewModel(channel: ReviewChannel())
    model.clip([.prose("one")], from: document)
    let sending = model.send(document)
    model.clip([.prose("late")], from: document)
    await sending?.value
    #expect(texts(model) == ["late"])
}

@Test
@MainActor
func reviewModelReleasesWhileSending() async {
    let channel = ReviewChannel()
    channel.isHeld = true
    weak var weakModel: ReviewModel?
    var sending: Task<Void, Never>?
    do {
        let model = ReviewModel(channel: channel)
        weakModel = model
        model.clip([.prose("one")], from: document)
        sending = model.send(document)
        while channel.attempts.isEmpty { await Task.yield() }
    }
    #expect(weakModel == nil)
    channel.isHeld = false
    await sending?.value
    #expect(channel.sent.count == 1)
}

@Test
@MainActor
func eachWindowHasItsOwnReviewUntilItCloses() throws {
    let session = ViewerSession(
        browsing: false,
        pairing: nil,
        history: HistoryModel(store: OpenHistoryStore(
            fileURL: FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        ))
    )
    let first = session.openLocal(title: "PLAN.md", markdown: "text")
    let second = session.openLocal(title: "PLAN.md", markdown: "text")
    session.makeDocumentWindow(first).clip([.prose("one")])
    #expect(session.makeDocumentWindow(second).review.items.isEmpty)
    // The system can tear a window down and build it again. The review is still there.
    let rebuilt = session.makeDocumentWindow(first)
    #expect(texts(rebuilt.review) == ["one"])
    #expect(rebuilt.review.items.first?.contentHash == ContentHash(of: "text"))
    #expect(rebuilt.review.macName == nil)
    session.releaseWindow(first)
    #expect(session.makeDocumentWindow(first).review.items.isEmpty)
}

@Test
@MainActor
func aLocalReviewIsSharedAsAMarkdownFile() async throws {
    let model = ReviewModel(channel: nil)
    model.clip([.prose("one")], from: document)
    let shared = SharedReview(review: try #require(model.review(of: document)))
    #expect(shared.fileName.hasPrefix("PLAN review "))
    #expect(shared.fileName.hasSuffix(".md"))
    let data = try await shared.exported(as: .markdown)
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.contains("document: \"PLAN.md\""))
    #expect(text.contains("> one"))
    #expect(!text.contains("mac:"))
    #expect(model.items.count == 1)
}

@MainActor
private final class ReviewChannel: DocumentChannel {
    let macName = "Office Mac"
    var failure: FerryClientError?
    var isHeld = false
    private(set) var attempts: [Review] = []
    private(set) var sent: [Review] = []

    func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody {
        throw .notFound
    }

    func send(_ review: Review) async throws(FerryClientError) {
        attempts.append(review)
        while isHeld { await Task.yield() }
        if let failure { throw failure }
        sent.append(review)
    }

    func watchNotices(_ handler: @escaping @MainActor (FerryDocumentNotice) -> Void) -> NoticeSubscription {
        NoticeSubscription {}
    }
}
