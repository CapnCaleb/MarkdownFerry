import FerryKit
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
    /// This Mac's pairing was reset since this device paired with it, so its key is for an identity that is gone.
    private(set) var wasReset: Bool

    @ObservationIgnored private let link: FerryMacLink

    init(mac: DiscoveredMac, pairing: FerryPairing, deviceName: String, wasReset: Bool = false) {
        self.wasReset = wasReset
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
    /// The Mac knew this device before and does not now.
    var noLongerRecognized: Bool {
        passcodePrompt == .storedKeyRejected || (wasReset && passcodePrompt == .firstTime)
    }
    var passcodeIsComplete: Bool { passcodeDigits.count == PairingPasscode.digitCount }

    /// How the Mac is advertised now, or nil when it left the network. Coming back connects again.
    func noteAdvertised(_ mac: DiscoveredMac?) {
        link.noteAdvertised(mac)
    }

    func connect() async {
        await link.connect()
    }

    func submitPasscode() async {
        guard let passcode = try? PairingPasscode(digits: passcodeDigits) else { return }
        await link.pair(passcode)
        if link.state == .connected {
            passcodeDigits = ""
            wasReset = false
        }
    }

    /// The scene is in front again.
    func resume() async {
        await link.resume()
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
