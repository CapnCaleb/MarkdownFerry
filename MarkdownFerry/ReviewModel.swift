import FerryKit
import Foundation
import Observation

/// The document a review is about, as it is on screen now.
struct ReviewedDocument: Equatable {
    var name: String
    var contentHash: ContentHash
}

/// One open document's review: its clips and notes, and sending them back to the Mac.
///
/// Everything here is in memory. Closing the document or quitting the app loses it.
@MainActor
@Observable
final class ReviewModel {
    enum Delivery: Equatable {
        case idle
        case sending
        case sent
        case failed(String)
    }

    private(set) var draft = ReviewDraft()
    private(set) var delivery = Delivery.idle
    /// Goes up with every clip. The document window confirms each one.
    private(set) var clipCount = 0
    /// The Mac the review goes back to. Nil for a file opened on this device, which is shared instead.
    let macName: String?

    @ObservationIgnored private let channel: (any DocumentChannel)?

    init(channel: (any DocumentChannel)?) {
        self.channel = channel
        macName = channel?.macName
    }

    var items: [ReviewItem] { draft.items }
    var isSending: Bool { delivery == .sending }

    func clip(_ quotes: [ReviewQuote], from document: ReviewedDocument) {
        guard draft.clip(quotes, contentHash: document.contentHash) else { return }
        clipCount += 1
        settle()
    }

    /// Adds an empty note at the end and returns its id, so the list can put the cursor in it.
    func addNote() -> ReviewItem.ID {
        settle()
        return draft.addNote()
    }

    func note(for id: ReviewItem.ID) -> String {
        draft.note(for: id)
    }

    func setNote(_ note: String, for id: ReviewItem.ID) {
        draft.setNote(note, for: id)
    }

    func remove(atOffsets offsets: IndexSet) {
        draft.remove(Set(offsets.map { draft.items[$0].id }))
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        draft.move(fromOffsets: source, toOffset: destination)
    }

    func discard() {
        draft.clear()
        settle()
    }

    /// The list closed. Notes nobody wrote in are dropped, and a finished send stops being announced.
    func finishEditing() {
        draft.removeBlankNotes()
        settle()
    }

    /// What would be sent or shared now. Nil when there is nothing in it.
    func review(of document: ReviewedDocument) -> Review? {
        draft.review(documentName: document.name, macName: macName, contentHash: document.contentHash)
    }

    /// Sends the review to the Mac. It is cleared only after the Mac says it is saved. A failure keeps it all.
    ///
    /// The task does not keep this model alive while it waits for the Mac.
    @discardableResult
    func send(_ document: ReviewedDocument) -> Task<Void, Never>? {
        guard let channel, !isSending, let review = review(of: document) else { return nil }
        delivery = .sending
        return Task { [weak self] in
            do {
                try await channel.send(review)
                self?.draft.finish(review)
                self?.delivery = .sent
            } catch let error as FerryClientError {
                self?.delivery = .failed(Self.message(for: error, macName: channel.macName))
            } catch {
                self?.delivery = .failed(Self.message(for: .connectionFailed, macName: channel.macName))
            }
        }
    }

    private func settle() {
        if !isSending {
            delivery = .idle
        }
    }

    private static func message(for error: FerryClientError, macName: String) -> String {
        switch error {
        case .notPaired:
            "This device is not paired with \(macName). Pair again, then send."
        case .unsupportedVersion:
            "\(macName) has a different version of MarkdownFerry. Update both apps."
        case .frameTooLarge:
            "This review is too large to send."
        case .reviewNotSaved:
            "\(macName) could not save the review."
        case .noReviewsFolder:
            "Choose a reviews folder on \(macName), then send again."
        default:
            "Couldn't reach \(macName). Check that MarkdownFerry is running there."
        }
    }
}
