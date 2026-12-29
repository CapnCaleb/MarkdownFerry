import FerryKit
import Foundation
import Network
import Observation
import UIKit

/// Browses for Macs, remembers which are paired, and keeps each open document's identity.
///
/// A served window is a ``DocumentWindowID`` plus the Mac and document it should fetch.
/// A local file's text is kept here too, in memory, so a window can be built again in
/// this process. An in-app document is removed when the reader closes it. After a relaunch
/// the map is empty, so a restored window has nothing to show.
/// History records the file name and the computer, not the text.
@MainActor
@Observable
final class ViewerSession {
    let browser = FerryBrowser()
    let deviceName: String
    let history: HistoryModel
    /// "On This iPhone" or "On This iPad". Local files are recorded under this name.
    let localComputerName: String
    private(set) var paired: Set<FerryDeviceID> = []

    @ObservationIgnored private let pairing: FerryPairing?
    /// Nil uses the device defaults at the moment a document is opened.
    @ObservationIgnored private let themesOverride: ReadingThemePreference?
    @ObservationIgnored private var libraries: [FerryDeviceID: MacLibraryModel] = [:]
    @ObservationIgnored private var opens: [DocumentWindowID: OpenRequest] = [:]
    /// Kept beside the opens, so a window the system tears down and builds again still has its review.
    @ObservationIgnored private var reviews: [DocumentWindowID: ReviewModel] = [:]

    private struct OpenRequest {
        enum Source {
            case mac(FerryDeviceID, DocumentID)
            case local(title: String, markdown: String)
        }

        let source: Source
    }

    /// Where the system puts a file when Open In copies it into the app.
    static var inboxDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appending(path: "Inbox", directoryHint: .isDirectory)
    }

    /// Macs on the network. A Debug build can add one named in its launch arguments, which comes first so it is
    /// the one used when this Mac is also running another copy of the server with the same id.
    var macs: [DiscoveredMac] {
        #if DEBUG
        DebugLaunchFixture.macs + browser.macs
        #else
        browser.macs
        #endif
    }

    var pairingAvailable: Bool { pairing != nil }

    convenience init() {
        let stored = try? FerryPairing(store: KeychainPairingKeyStore())
        self.init(
            browsing: true,
            pairing: stored,
            localComputerName: HistoryModel.computerName(on: UIDevice.current.userInterfaceIdiom)
        )
    }

    /// `browsing` is false for previews and tests, which must not publish a browse.
    init(
        browsing: Bool,
        pairing: FerryPairing?,
        themes: ReadingThemePreference? = nil,
        history: HistoryModel? = nil,
        localComputerName: String = HistoryModel.computerName(on: .phone)
    ) {
        self.pairing = pairing
        self.themesOverride = themes
        self.localComputerName = localComputerName
        self.history = history ?? HistoryModel(
            store: OpenHistoryStore(fileURL: OpenHistoryStore.applicationSupportURL)
        )
        deviceName = ViewerDeviceName.current
        if browsing {
            browser.start()
        }
        refreshPaired()
    }

    func isPaired(_ id: FerryDeviceID) -> Bool {
        paired.contains(id)
    }

    func refreshPaired() {
        guard let pairing else {
            paired = []
            return
        }
        paired = Set((try? pairing.trustedDeviceIDs()) ?? [])
    }

    /// The library for `mac`, created on the first request. The endpoint is kept current.
    func library(for mac: DiscoveredMac) -> MacLibraryModel? {
        guard let pairing else { return nil }
        if let existing = libraries[mac.id] {
            existing.use(endpoint: mac.endpoint)
            return existing
        }
        let model = MacLibraryModel(mac: mac, pairing: pairing, deviceName: deviceName)
        libraries[mac.id] = model
        return model
    }

    func existingLibrary(_ id: FerryDeviceID) -> MacLibraryModel? {
        libraries[id]
    }

    /// The theme a document opened now should copy. A nil override reads the device defaults then.
    private var themes: ReadingThemePreference {
        themesOverride ?? .standard
    }

    /// Records a new window. The caller opens that id. The text is fetched by the window.
    ///
    /// This does not record history. The library passes the names into the other `open`.
    func open(macID: FerryDeviceID, documentID: DocumentID) -> DocumentWindowID {
        let id = DocumentWindowID()
        opens[id] = OpenRequest(source: .mac(macID, documentID))
        return id
    }

    /// Records a new window and the name under `computerName`. The caller opens that id.
    func open(
        macID: FerryDeviceID,
        documentID: DocumentID,
        fileName: String,
        computerName: String
    ) -> DocumentWindowID {
        let windowID = open(macID: macID, documentID: documentID)
        history.record(fileName: fileName, computerName: computerName)
        return windowID
    }

    /// Reads `url` into memory and records a window for it. The caller opens that id.
    ///
    /// History gets the file name after the read succeeds. A failure records nothing.
    func openFile(at url: URL) throws(LocalMarkdownError) -> DocumentWindowID {
        let document = try LocalMarkdownFile.read(url, inboxDirectory: Self.inboxDirectory)
        let windowID = openLocal(title: document.title, markdown: document.markdown)
        history.record(fileName: document.title, computerName: localComputerName)
        return windowID
    }

    /// Records a window whose text is already in memory. This does not record history.
    func openLocal(title: String, markdown: String) -> DocumentWindowID {
        let id = DocumentWindowID()
        opens[id] = OpenRequest(source: .local(title: title, markdown: markdown))
        return id
    }

    /// Drops the text and the review kept for a document the reader closed inside this scene.
    ///
    /// An iPad window is not released here. Its text stays for this process so that
    /// window can be built again. A model made for `windowID` after this is the gone state.
    /// This does not record history.
    func releaseWindow(_ windowID: DocumentWindowID) {
        opens.removeValue(forKey: windowID)
        reviews.removeValue(forKey: windowID)
    }

    private func review(for windowID: DocumentWindowID, channel: (any DocumentChannel)?) -> ReviewModel {
        if let existing = reviews[windowID] { return existing }
        let review = ReviewModel(channel: channel)
        reviews[windowID] = review
        return review
    }

    /// A window the user opened in this process, or a restored window with nothing to show.
    ///
    /// Rebuilding a window does not record history. A restored id has no text and no new row.
    func makeDocumentWindow(_ windowID: DocumentWindowID?) -> DocumentWindowModel {
        guard let windowID, let request = opens[windowID] else {
            return .restored(preference: themes)
        }
        switch request.source {
        case .mac(let macID, let documentID):
            guard let library = libraries[macID] else {
                return .restored(preference: themes)
            }
            return DocumentWindowModel(
                windowID: windowID,
                documentID: documentID,
                channel: library,
                review: review(for: windowID, channel: library),
                preference: themes
            )
        case .local(let title, let markdown):
            return DocumentWindowModel(
                windowID: windowID,
                title: title,
                markdown: markdown,
                review: review(for: windowID, channel: nil),
                preference: themes
            )
        }
    }
}
