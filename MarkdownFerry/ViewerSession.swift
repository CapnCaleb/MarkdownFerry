import FerryKit
import Network
import Observation

/// Browses for Macs, remembers which are paired, and keeps each open window's identity.
///
/// An open window is a ``DocumentWindowID`` plus the Mac and document it should fetch.
/// The text is not stored here. After a relaunch the map is empty, so a restored window
/// has nothing to show.
@MainActor
@Observable
final class ViewerSession {
    let browser = FerryBrowser()
    let deviceName: String
    private(set) var paired: Set<FerryDeviceID> = []

    @ObservationIgnored private let pairing: FerryPairing?
    @ObservationIgnored private let themes: ReadingThemePreference
    @ObservationIgnored private var libraries: [FerryDeviceID: MacLibraryModel] = [:]
    @ObservationIgnored private var opens: [DocumentWindowID: OpenRequest] = [:]

    private struct OpenRequest {
        let macID: FerryDeviceID
        let documentID: DocumentID
    }

    var pairingAvailable: Bool { pairing != nil }

    convenience init() {
        let stored = try? FerryPairing(store: KeychainPairingKeyStore())
        self.init(browsing: true, pairing: stored)
    }

    /// `browsing` is false for previews and tests, which must not publish a browse.
    init(browsing: Bool, pairing: FerryPairing?, themes: ReadingThemePreference = .standard) {
        self.pairing = pairing
        self.themes = themes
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

    /// Records a new window. The caller opens that id. The text is fetched by the window.
    func open(macID: FerryDeviceID, documentID: DocumentID) -> DocumentWindowID {
        let id = DocumentWindowID()
        opens[id] = OpenRequest(macID: macID, documentID: documentID)
        return id
    }

    /// A window the user opened in this process, or a restored window with nothing to show.
    func makeDocumentWindow(_ windowID: DocumentWindowID?) -> DocumentWindowModel {
        guard let windowID,
              let request = opens[windowID],
              let library = libraries[request.macID] else {
            return .restored(preference: themes)
        }
        return DocumentWindowModel(
            windowID: windowID,
            documentID: request.documentID,
            channel: library,
            preference: themes
        )
    }
}
