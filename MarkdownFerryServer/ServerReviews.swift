import CoreTransferable
import FerryKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// One review a device sent. The file on disk is the review. This is only the row.
struct ReceivedReview: Identifiable, Equatable {
    let id: ReviewID
    let file: URL
    let documentName: String
    let deviceName: String
    let receivedAt: Date

    var fileName: String { file.lastPathComponent }
    var dragged: DraggedReview { DraggedReview(file: file) }
}

/// A review dragged out of the window: the markdown file for Finder and other apps, and its location for
/// an app that takes a path, such as Terminal.
nonisolated struct DraggedReview: Transferable {
    let file: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .markdown) { SentTransferredFile($0.file) }
            .suggestedFileName { $0.file.lastPathComponent }
        ProxyRepresentation(exporting: \.file)
    }
}

/// The reviews received since launch, newest first. Each one is saved before it is listed.
///
/// Quitting forgets the list, like the list of vended files. The files stay in the folder.
@MainActor
@Observable
final class ServerReviews {
    private(set) var received: [ReceivedReview] = []
    private(set) var status: String?

    let folder: ReviewFolder
    @ObservationIgnored private let downloads: URL
    /// Called after a review is saved and listed.
    @ObservationIgnored var onArrival: (ReceivedReview) -> Void = { _ in }

    init(folder: ReviewFolder = .documents, downloads: URL = .downloadsDirectory) {
        self.folder = folder
        self.downloads = downloads
    }

    /// Saves `review` and lists it. False when it could not be saved, which the device is then told.
    func receive(_ review: Review, from deviceName: String, at date: Date = Date()) async -> Bool {
        do {
            let file = try await folder.save(review)
            // A retry of a review that did arrive is the same row, not a second one.
            received.removeAll { $0.id == review.id }
            let row = ReceivedReview(
                id: review.id,
                file: file,
                documentName: review.documentName,
                deviceName: deviceName,
                receivedAt: date
            )
            received.insert(row, at: 0)
            status = nil
            onArrival(row)
            return true
        } catch {
            status = "A review from \(deviceName) could not be saved in Documents. Allow access in System Settings, Privacy & Security, Files & Folders."
            return false
        }
    }

    /// Copies the file into Downloads under a name that is not taken.
    func saveToDownloads(_ review: ReceivedReview) async {
        do {
            let copy = try await ReviewFolder.copy(review.file, into: downloads)
            status = "Saved \(copy.lastPathComponent) to Downloads."
        } catch {
            switch error {
            case .missing:
                status = missing(review)
            case .notWritten:
                status = "\(review.fileName) could not be saved to Downloads."
            }
        }
    }

    /// Whether the file is still where it was saved. Says so in the window when it is not.
    func isAvailable(_ review: ReceivedReview) -> Bool {
        guard FileManager.default.fileExists(atPath: review.file.path) else {
            status = missing(review)
            return false
        }
        return true
    }

    func finishedExport(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            status = "Saved \(url.lastPathComponent)."
        case .failure:
            status = "The review could not be saved there."
        }
    }

    /// Removes the row. The file stays in the folder.
    func remove(_ id: ReviewID) {
        received.removeAll { $0.id == id }
        status = nil
    }

    private func missing(_ review: ReceivedReview) -> String {
        "\(review.fileName) is no longer in \(ReviewFolder.folderName)."
    }
}
