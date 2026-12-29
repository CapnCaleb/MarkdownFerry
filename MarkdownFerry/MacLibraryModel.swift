import FerryKit
import Network
import Observation

/// One Mac's connection, passcode, and document list.
///
/// The rows are names and hashes. Opening a document fetches the text into that window.
@MainActor
@Observable
final class MacLibraryModel: DocumentChannel {
    let macID: FerryDeviceID
    let macName: String
    var passcodeDigits = ""

    @ObservationIgnored private let link: FerryMacLink

    init(mac: DiscoveredMac, pairing: FerryPairing, deviceName: String) {
        macID = mac.deviceID
        macName = mac.name
        link = FerryMacLink(
            macID: mac.deviceID,
            endpoint: mac.endpoint,
            pairing: pairing,
            deviceName: deviceName
        )
    }

    var phase: FerryMacLink.State { link.state }
    var documents: [DocumentListing] { link.listings }
    /// The same rows grouped for the list: each watched folder, then the dropped files.
    var sections: [DocumentSection] { DocumentSection.sections(for: link.listings) }
    var passcodePrompt: FerryMacLink.PasscodePrompt? { link.passcodePrompt }
    var hasStoredKey: Bool { link.hasStoredKey }

    func use(endpoint: NWEndpoint) {
        link.update(endpoint: endpoint)
    }

    func connect() async {
        await link.connect()
    }

    func submitPasscode() async {
        guard let passcode = try? PairingPasscode(digits: passcodeDigits) else { return }
        await link.pair(passcode)
        if link.state == .connected {
            passcodeDigits = ""
        }
    }

    func refresh() async {
        await link.refresh()
    }

    func retry() async {
        await link.retry()
    }

    func unpair() {
        passcodeDigits = ""
        link.unpair()
    }

    func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody {
        try await link.fetch(id)
    }

    func send(_ review: Review) async throws(FerryClientError) {
        try await link.send(review)
    }

    func watchNotices(_ handler: @escaping @MainActor (FerryDocumentNotice) -> Void) -> NoticeSubscription {
        let token = link.addNoticeHandler(handler)
        let link = link
        return NoticeSubscription {
            link.removeNoticeHandler(token)
        }
    }
}
