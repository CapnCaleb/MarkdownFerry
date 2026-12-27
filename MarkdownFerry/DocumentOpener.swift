import Foundation
import Observation

/// Where one open goes.
enum DocumentDestination: Equatable {
    /// A new window. The scene supports more than one.
    case window
    /// Inside the scene that is already open.
    case inApp
}

/// Chooses a new window or this scene, and holds the document shown in this scene.
///
/// iPhone cannot open a second scene, so `openWindow` fails there even when the
/// scene manifest allows multiple scenes. The choice is `supportsMultipleWindows`,
/// which is false on iPhone and true on iPad when that manifest key is set.
///
/// A second in-app open replaces the one on screen. iPhone has nowhere to put
/// another one, and the previous text is dropped. History is recorded by
/// `ViewerSession` before ``openDocument(_:in:supportsMultipleWindows:openWindow:)``.
/// Presenting, dismissing, and rebuilding the view do not record.
@MainActor
@Observable
final class DocumentOpener {
    /// The document covering this scene. Nil when the reader is on History or Macs.
    private(set) var presented: DocumentWindowID?
    /// The next file URL the root view should open. Nil when nothing is waiting.
    private(set) var pendingFileURL: URL?

    /// File URLs waiting behind ``pendingFileURL``.
    @ObservationIgnored private var queuedFileURLs: [URL] = []
    /// URLs the root view is opening right now. A second delivery is the same open.
    @ObservationIgnored private var handlingFileURLs: Set<URL> = []
    /// The file URL last handed to the root view.
    @ObservationIgnored private var openedFileURL: URL?

    /// A scene that supports multiple windows opens one. Any other scene stays in-app.
    func destination(supportsMultipleWindows: Bool) -> DocumentDestination {
        supportsMultipleWindows ? .window : .inApp
    }

    /// Opens `windowID` in a new window, or over this scene.
    ///
    /// The closure runs only for a new window. An in-app open that replaces another
    /// drops that other id from `session`.
    func openDocument(
        _ windowID: DocumentWindowID,
        in session: ViewerSession,
        supportsMultipleWindows: Bool,
        openWindow: (DocumentWindowID) -> Void
    ) {
        switch destination(supportsMultipleWindows: supportsMultipleWindows) {
        case .window:
            openWindow(windowID)
        case .inApp:
            let replaced = presented
            presented = windowID
            if let replaced, replaced != windowID {
                session.releaseWindow(replaced)
            }
        }
    }

    /// Closes the in-app document and drops its text from `session`.
    func dismiss(in session: ViewerSession) {
        guard let current = presented else { return }
        presented = nil
        session.releaseWindow(current)
    }

    /// Keeps a file URL for the root view. A URL that is already waiting, in the
    /// middle of opening, or already opened and gone from disk, is not a second open.
    ///
    /// A file that is still on disk can be opened again. That is a new copy, including
    /// a later Open In of the same name. Anything that is not a file URL is ignored.
    func receive(fileURL: URL) {
        guard fileURL.isFileURL else { return }
        if handlingFileURLs.contains(fileURL) || fileURL == pendingFileURL || queuedFileURLs.contains(fileURL) {
            return
        }
        if fileURL == openedFileURL, !FileManager.default.fileExists(atPath: fileURL.path) {
            return
        }
        if pendingFileURL == nil {
            pendingFileURL = fileURL
        } else {
            queuedFileURLs.append(fileURL)
        }
    }

    /// Every file URL waiting, in the order they arrived. The root view opens each one.
    ///
    /// A second take is empty until another URL arrives. The returned URLs stay in
    /// ``handlingFileURLs`` until ``finishedOpening(_:)``.
    func takePendingFileURLs() -> [URL] {
        var urls: [URL] = []
        if let pendingFileURL {
            urls.append(pendingFileURL)
        }
        urls.append(contentsOf: queuedFileURLs)
        pendingFileURL = nil
        queuedFileURLs.removeAll()
        handlingFileURLs.formUnion(urls)
        return urls
    }

    /// The root view finished opening `url`, whether that open showed a document or failed.
    func finishedOpening(_ url: URL) {
        handlingFileURLs.remove(url)
        openedFileURL = url
    }
}
