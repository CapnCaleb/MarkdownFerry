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

/// `DebugServerFixture` looks for this. Without it the app hosting these tests would read this Mac's real pairing keys.
@Test
func theTestHostIsRecognized() {
    #expect(ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil)
}

@Test
@MainActor
func serverSessionReleasesWithoutAdvertising() {
    weak var weakSession: ServerSession?
    do {
        let session = ServerSession(
            advertise: false,
            keys: ServerMemoryKeyStore(),
            installID: UUID(),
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

/// Keys in memory, that can be made to refuse as the Keychain does.
nonisolated final class ServerMemoryKeyStore: PairingKeyStore, Sendable {
    private let values = Mutex<[String: Data]>([:])
    private let refusal = Mutex<(status: OSStatus, prefix: String)?>(nil)
    private let readCount = Mutex(0)

    /// How many items have been read, each of which macOS could ask about.
    var reads: Int { readCount.withLock { $0 } }

    /// Refuses to read accounts that start with `prefix`, or to delete anything.
    func refuse(_ status: OSStatus, accounts prefix: String = "") {
        refusal.withLock { $0 = (status, prefix) }
    }

    func allow() {
        refusal.withLock { $0 = nil }
    }

    private func check(_ account: String) throws(PairingKeyStoreError) {
        if let refusal = refusal.withLock({ $0 }), account.hasPrefix(refusal.prefix) {
            throw .failed(refusal.status)
        }
    }

    func data(for account: String) throws(PairingKeyStoreError) -> Data? {
        readCount.withLock { $0 += 1 }
        try check(account)
        return values.withLock { $0[account] }
    }

    func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        values.withLock { stored in
            stored[account] = data
        }
    }

    func remove(_ account: String) throws(PairingKeyStoreError) {
        try check(account)
        values.withLock { stored in
            _ = stored.removeValue(forKey: account)
        }
    }

    func accounts() throws(PairingKeyStoreError) -> [String] {
        values.withLock { Array($0.keys) }
    }
}
