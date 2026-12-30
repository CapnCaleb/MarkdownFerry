import CoreTransferable
import FerryKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// One review a device sent. The file on disk is the review. This is only the row.
struct ReceivedReview: Identifiable {
    let id: ReviewID
    let file: URL
    /// The folder it was saved in, kept open so the row still works after another folder is chosen.
    let folder: ReviewFolder
    let documentName: String
    let deviceName: String
    let receivedAt: Date

    var fileName: String { file.lastPathComponent }
    var dragged: DraggedReview { DraggedReview(file: file, folder: folder) }
}

/// A review dragged out of the window: the markdown file for Finder and other apps, and its location for
/// an app that takes a path, such as Terminal.
nonisolated struct DraggedReview: Transferable {
    let file: URL
    /// Keeps the file readable until the drag is over.
    let folder: ReviewFolder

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
    /// Goes up when a review is turned away for want of a folder. The app brings the warning into view.
    private(set) var refusalCount = 0

    let folder: ServerReviewsFolder
    @ObservationIgnored private let downloads: URL
    /// Called after a review is saved and listed.
    @ObservationIgnored var onArrival: (ReceivedReview) -> Void = { _ in }
    /// Called with the device's name after its review is turned away for want of a folder.
    @ObservationIgnored var onRefusal: (String) -> Void = { _ in }

    init(folder: ServerReviewsFolder, downloads: URL = .downloadsDirectory) {
        self.folder = folder
        self.downloads = downloads
    }

    /// Makes `url` the folder for reviews from now on. The ones already listed stay where they are.
    func choose(_ url: URL) async {
        if await folder.choose(url) {
            status = nil
        } else {
            status = "Reviews can't be saved in \(url.lastPathComponent). Choose another folder."
        }
    }

    func revealFolder() {
        if !folder.reveal() {
            status = "The reviews folder could not be shown in Finder."
        }
    }

    /// Saves `review` and lists it. The device is told what this returns. A review that is not saved is not kept.
    func receive(_ review: Review, from deviceName: String, at date: Date = Date()) async -> ReviewReceipt {
        guard let folder = await folder.locate() else { return refuse(from: deviceName) }
        do {
            let file = try await folder.save(review)
            // A retry of a review that did arrive is the same row, not a second one.
            received.removeAll { $0.id == review.id }
            let row = ReceivedReview(
                id: review.id,
                file: file,
                folder: folder,
                documentName: review.documentName,
                deviceName: deviceName,
                receivedAt: date
            )
            received.insert(row, at: 0)
            status = nil
            onArrival(row)
            return .saved
        } catch {
            if error == .noFolder {
                self.folder.check()
                return refuse(from: deviceName)
            }
            status = "A review from \(deviceName) could not be saved in \(folder.directory.lastPathComponent)."
            return .notSaved
        }
    }

    private func refuse(from deviceName: String) -> ReviewReceipt {
        status = "A review from \(deviceName) was not saved. Choose a folder, then send it again."
        refusalCount += 1
        onRefusal(deviceName)
        return .noFolder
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
            case .notWritten, .noFolder:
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

    /// Lets go of the folder and of each listed review's. The files stay. For quitting.
    func close() {
        received = []
        folder.close()
    }

    private func missing(_ review: ReceivedReview) -> String {
        "\(review.fileName) is no longer in \(review.folder.directory.lastPathComponent)."
    }
}
