import Foundation
import Synchronization
import UniformTypeIdentifiers
import Testing
import FerryKit
@testable import MarkdownFerryServer

@Test
@MainActor
func serverDocumentsRelease() {
    weak var weakDocuments: ServerDocuments?
    do {
        let documents = ServerDocuments(registry: VendedDocumentRegistry())
        weakDocuments = documents
    }
    #expect(weakDocuments == nil)
}

@Test
@MainActor
func serverDevicesReleaseWithAStore() throws {
    weak var weakDevices: ServerDevices?
    do {
        let devices = ServerDevices(pairing: try FerryPairing(store: ServerMemoryKeyStore()))
        weakDevices = devices
        #expect(devices.passcode?.digits.count == PairingPasscode.digitCount)
        devices.notePaired()
    }
    #expect(weakDevices == nil)
}

@Test
@MainActor
func serverDevicesRelease() {
    weak var weakDevices: ServerDevices?
    do {
        let devices = ServerDevices.unavailable()
        weakDevices = devices
    }
    #expect(weakDevices == nil)
}

@Test
@MainActor
func serverSessionReleasesWithoutAdvertising() {
    weak var weakSession: ServerSession?
    do {
        let session = ServerSession(
            advertise: false,
            keys: ServerMemoryKeyStore(),
            savedFolders: WatchedFolderStore(defaults: UserDefaults(suiteName: "MarkdownFerryServerTests.empty")!)
        )
        weakSession = session
        #expect(session.documents.documents.isEmpty)
    }
    #expect(weakSession == nil)
}

@Test
@MainActor
func vendedFileRulesAcceptMarkdownAndPlainText() {
    #expect(VendedFileRules.accepts(fileExtension: "md", contentType: nil))
    #expect(VendedFileRules.accepts(fileExtension: "markdown", contentType: nil))
    #expect(VendedFileRules.accepts(fileExtension: "txt", contentType: nil))
    #expect(VendedFileRules.accepts(fileExtension: "text", contentType: nil))
    #expect(VendedFileRules.accepts(fileExtension: "MD", contentType: nil))
    #expect(VendedFileRules.accepts(fileExtension: "mdown", contentType: .markdown))
    #expect(VendedFileRules.accepts(fileExtension: "", contentType: .plainText))
    #expect(!VendedFileRules.accepts(fileExtension: "", contentType: nil))
    #expect(!VendedFileRules.accepts(fileExtension: "png", contentType: .png))
    #expect(!VendedFileRules.accepts(fileExtension: "swift", contentType: .swiftSource))
    #expect(!VendedFileRules.accepts(fileExtension: "", contentType: .swiftSource))
}

@Test
@MainActor
func locationHintIsRelativeToHome() {
    let home = FileManager.default.homeDirectoryForCurrentUser
    let nested = home.appending(path: "Notes/Ferry.md")
    #expect(VendedFileRules.displayName(for: nested) == "Ferry.md")
    #expect(VendedFileRules.locationHint(for: nested) == "~/Notes")
    #expect(VendedFileRules.locationHint(for: home.appending(path: "Ferry.md")) == "~")

    let elsewhere = URL(fileURLWithPath: "/opt/docs/Ferry.md")
    #expect(VendedFileRules.locationHint(for: elsewhere) == "/opt/docs")
}

@Test
@MainActor
func trustedDeviceLabelUsesTheHelloName() {
    let peer = FerryDeviceID()
    let named = TrustedDevice(id: peer, name: "iPhone")
    #expect(named.label == "iPhone")
    #expect(named.showsName)
    let bare = TrustedDevice(id: peer, name: "")
    #expect(bare.label == peer.rawValue.uuidString)
    #expect(!bare.showsName)
}

@Test
@MainActor
func unpairForwardsTheDevice() throws {
    let devices = ServerDevices(pairing: try FerryPairing(store: ServerMemoryKeyStore()))
    let peer = FerryDeviceID()
    let forwarded = ForwardedPeer()
    devices.onUnpair = { forwarded.peer = $0 }
    devices.unpair(peer)
    #expect(forwarded.peer == peer)
    #expect(devices.trusted.isEmpty)
    #expect(devices.passcode?.digits.count == PairingPasscode.digitCount)
    devices.notePaired()
    #expect(devices.passcode?.digits.count == PairingPasscode.digitCount)
}

@MainActor
private final class ForwardedPeer {
    var peer: FerryDeviceID?
}

nonisolated final class ServerMemoryKeyStore: PairingKeyStore, Sendable {
    private let values = Mutex<[String: Data]>([:])

    func data(for account: String) throws(PairingKeyStoreError) -> Data? {
        values.withLock { $0[account] }
    }

    func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        values.withLock { stored in
            stored[account] = data
        }
    }

    func remove(_ account: String) throws(PairingKeyStoreError) {
        values.withLock { stored in
            _ = stored.removeValue(forKey: account)
        }
    }

    func accounts() throws(PairingKeyStoreError) -> [String] {
        values.withLock { Array($0.keys) }
    }
}
