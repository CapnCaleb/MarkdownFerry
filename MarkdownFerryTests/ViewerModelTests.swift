import Foundation
import Network
import Synchronization
import Testing
import FerryKit
@testable import MarkdownFerry

@Test
@MainActor
func viewerSessionReleasesWithoutBrowsing() throws {
    weak var weakSession: ViewerSession?
    do {
        let session = ViewerSession(browsing: false, pairing: try FerryPairing(store: ViewerMemoryKeyStore()))
        weakSession = session
        #expect(session.browser.macs.isEmpty)
        #expect(session.pairingAvailable)
    }
    #expect(weakSession == nil)
}

@Test
@MainActor
func macLibraryReleasesWithoutConnecting() throws {
    weak var weakModel: MacLibraryModel?
    do {
        let model = MacLibraryModel(
            mac: sampleMac,
            pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
            deviceName: "iPhone"
        )
        weakModel = model
        #expect(model.macName == "Office Mac")
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func documentWindowReleases() {
    weak var weakModel: DocumentWindowModel?
    do {
        let model = DocumentWindowModel.restored()
        weakModel = model
        #expect(model.phase == .gone)
        #expect(model.text == nil)
    }
    #expect(weakModel == nil)
}

@Test
@MainActor
func restoredWindowKeepsNoText() async {
    let model = DocumentWindowModel.restored()
    model.loadIfNeeded()
    await waitForPhase(model)
    #expect(model.phase == .gone)
    #expect(model.text == nil)
    #expect(!model.updateAvailable)
}

@Test
@MainActor
func reopeningFetchesAgainAndANoticeDoesNotReplaceTheText() async {
    let first = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: first)
    let model = DocumentWindowModel(windowID: DocumentWindowID(), documentID: first.id, channel: channel)
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    #expect(model.text == "hello")
    #expect(channel.fetches == 1)

    channel.push(.changed(id: first.id, contentHash: ContentHash(of: "edited")))
    #expect(model.updateAvailable)
    #expect(model.text == "hello")

    channel.body = DocumentBody(id: first.id, displayName: "Notes.md", markdown: "edited")
    await model.reload()
    #expect(model.text == "edited")
    #expect(!model.updateAvailable)
    #expect(channel.fetches == 2)

    let again = DocumentWindowModel(windowID: DocumentWindowID(), documentID: first.id, channel: channel)
    again.loadIfNeeded()
    await waitUntil { again.phase == .ready }
    #expect(again.text == "edited")
    #expect(channel.fetches == 3)
}

@Test
@MainActor
func aNoticeForAnotherDocumentDoesNotOfferAReload() async {
    let body = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: body)
    let model = DocumentWindowModel(windowID: DocumentWindowID(), documentID: body.id, channel: channel)
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    channel.push(.changed(id: DocumentID(), contentHash: ContentHash(of: "other")))
    #expect(!model.updateAvailable)
    #expect(model.text == "hello")
    channel.push(.removed(id: body.id))
    #expect(model.removed)
    #expect(model.text == "hello")
    #expect(!model.updateAvailable)
}

@Test
@MainActor
func anAddedDocumentDoesNotReplaceOpenText() async {
    let body = DocumentBody(id: DocumentID(), displayName: "Notes.md", markdown: "hello")
    let channel = ScriptedChannel(body: body)
    let model = DocumentWindowModel(windowID: DocumentWindowID(), documentID: body.id, channel: channel)
    model.loadIfNeeded()
    await waitUntil { model.phase == .ready }
    channel.push(.added(DocumentListing(
        id: DocumentID(),
        displayName: "Other.md",
        contentHash: ContentHash(of: "other"),
        modifiedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )))
    #expect(model.text == "hello")
    #expect(!model.updateAvailable)
    #expect(!model.removed)
}

@Test
@MainActor
func selectionMenuAddsActionsOnlyForANonEmptySelection() {
    let clip = SelectionMenuAction(title: "Clip", systemImage: "doc.on.clipboard") { _ in }
    #expect(SelectionMenu.actions(from: [], selectedText: "hello").isEmpty)
    #expect(SelectionMenu.actions(from: [clip], selectedText: "").isEmpty)
    #expect(SelectionMenu.actions(from: [clip], selectedText: "hello").map(\.title) == ["Clip"])
}

@Test
@MainActor
func unpairedMacAsksForAPasscode() async throws {
    let model = MacLibraryModel(
        mac: sampleMac,
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        deviceName: "iPhone"
    )
    await model.connect()
    #expect(model.phase == .needsPasscode)
    #expect(model.passcodePrompt == .firstTime)
    #expect(model.documents.isEmpty)
    #expect(!model.hasStoredKey)
}

@Test
@MainActor
func aRestoredIdentifierIsNotAnOpenDocument() throws {
    let session = ViewerSession(browsing: false, pairing: try FerryPairing(store: ViewerMemoryKeyStore()))
    let mac = sampleMac
    let library = try #require(session.library(for: mac))
    #expect(library.macID == mac.id)
    let documentID = DocumentID()
    let windowID = session.open(macID: mac.id, documentID: documentID)
    let opened = session.makeDocumentWindow(windowID)
    #expect(opened.phase == .loading)
    #expect(opened.text == nil)

    let restored = session.makeDocumentWindow(DocumentWindowID())
    #expect(restored.phase == .gone)
    #expect(restored.text == nil)

    let data = try JSONEncoder().encode(windowID)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("hello"))
    #expect(!text.contains(documentID.rawValue.uuidString))
    let decoded = try JSONDecoder().decode(DocumentWindowID.self, from: data)
    #expect(decoded == windowID)
}

@Test
@MainActor
func unpairClearsTheLibraryList() async throws {
    let pairing = try FerryPairing(store: ViewerMemoryKeyStore())
    let model = MacLibraryModel(mac: sampleMac, pairing: pairing, deviceName: "iPhone")
    await model.connect()
    model.unpair()
    #expect(model.phase == .needsPasscode)
    #expect(model.documents.isEmpty)
    #expect(try pairing.isPaired(with: model.macID) == false)
}

private let sampleMac = DiscoveredMac(
    deviceID: FerryDeviceID(rawValue: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!),
    name: "Office Mac",
    endpoint: .hostPort(host: "127.0.0.1", port: 9)
)

@MainActor
private func waitForPhase(_ model: DocumentWindowModel) async {
    await waitUntil { model.phase != .loading }
}

@MainActor
private func waitUntil(_ ready: () -> Bool) async {
    for _ in 0..<50 {
        if ready() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
private final class ScriptedChannel: DocumentChannel {
    var body: DocumentBody
    private(set) var fetches = 0
    private var handler: (@MainActor (FerryDocumentNotice) -> Void)?

    init(body: DocumentBody) {
        self.body = body
    }

    func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody {
        fetches += 1
        guard id == body.id else { throw .notFound }
        return body
    }

    func watchNotices(_ handler: @escaping @MainActor (FerryDocumentNotice) -> Void) -> NoticeSubscription {
        self.handler = handler
        return NoticeSubscription {}
    }

    func push(_ notice: FerryDocumentNotice) {
        handler?(notice)
    }
}

private final class ViewerMemoryKeyStore: PairingKeyStore, Sendable {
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
