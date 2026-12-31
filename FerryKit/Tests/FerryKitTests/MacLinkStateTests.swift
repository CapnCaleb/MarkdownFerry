import Foundation
import Network
import Security
import Testing
@testable import FerryKit

/// A Mac on loopback that can be turned off, turned on at a new port, and reset, as the menu bar app would.
@MainActor
private final class LoopbackMac {
    let store = MemoryPairingKeyStore()
    let documents = FerryDocumentServer(registry: VendedDocumentRegistry())
    let passcode: PairingPasscode
    private(set) var pairing: FerryPairing
    private var listener: NWListener?
    /// Connections that reached this Mac, whatever came of them.
    private(set) var arrivals = 0
    private(set) var advertisement: DiscoveredMac?

    init() throws {
        passcode = try PairingPasscode(digits: "042815")
        pairing = try FerryPairing(store: store)
    }

    func turnOn() async throws {
        let listener = try NWListener(using: pairing.listenerParameters(passcode: passcode), on: .any)
        let ready = Gate<NWEndpoint.Port>()
        listener.stateUpdateHandler = { state in
            if case .ready = state, let port = listener.port { ready.succeed(port) }
        }
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in
                guard let self else { return connection.cancel() }
                self.arrivals += 1
                guard let admission = try? await self.pairing.receive(connection) else { return connection.cancel() }
                switch admission {
                case .paired(let peer), .trusted(let peer): self.documents.serve(connection, peer: peer)
                }
            }
        }
        listener.start(queue: .global())
        self.listener = listener
        advertisement = DiscoveredMac(
            deviceID: pairing.localDeviceID,
            name: "Office Mac",
            endpoint: .hostPort(host: "127.0.0.1", port: try await ready.wait(within: TestTiming.ready)),
            run: UUID().uuidString
        )
    }

    /// Listens again with the keys it has now, and keeps its connections, as the app does after a device pairs.
    func restartListener() async throws {
        listener?.cancel()
        try await turnOn()
    }

    /// Stops listening and hangs up. The port then refuses, as a Mac without the app running does.
    func turnOff() async throws {
        let gone = Gate<Void>()
        listener?.stateUpdateHandler = { if case .cancelled = $0 { gone.succeed(()) } }
        listener?.cancel()
        listener = nil
        documents.disconnectAll()
        try await gone.wait(within: TestTiming.ready)
    }

    func link(for viewer: FerryPairing) throws -> FerryMacLink {
        FerryMacLink(
            macID: pairing.localDeviceID,
            endpoint: try #require(advertisement).endpoint,
            pairing: viewer,
            deviceName: "iPhone"
        )
    }
}

@MainActor
private func pairedLink(_ mac: LoopbackMac) async throws -> (FerryMacLink, FerryPairing) {
    try await mac.turnOn()
    let viewer = try FerryPairing(store: MemoryPairingKeyStore())
    let link = try mac.link(for: viewer)
    link.noteAdvertised(mac.advertisement)
    await link.connect()
    #expect(link.state == .needsPasscode)
    await link.pair(mac.passcode)
    try #require(link.state == .connected)
    try await mac.restartListener()
    link.noteAdvertised(mac.advertisement)
    return (link, viewer)
}

@MainActor
private func eventually(_ link: FerryMacLink, is state: FerryMacLink.State) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    while link.state != state {
        if ContinuousClock.now >= deadline { throw TimedOut() }
        try await Task.sleep(for: TestTiming.poll)
    }
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aPairedMacThatIsOffIsUnreachableAndNeverAsksForACode() async throws {
    let mac = try LoopbackMac()
    let (link, viewer) = try await pairedLink(mac)
    try await mac.turnOff()
    link.noteAdvertised(nil)
    try await eventually(link, is: .failed(.unreachable))
    #expect(link.passcodePrompt == nil)

    await link.retry()
    #expect(link.state == .failed(.unreachable))
    #expect(link.passcodePrompt == nil)

    // A fresh link, which is what a relaunch makes.
    let relaunched = try mac.link(for: viewer)
    await relaunched.connect()
    #expect(relaunched.state == .failed(.unreachable))
    #expect(relaunched.passcodePrompt == nil)
    #expect(try viewer.isPaired(with: mac.pairing.localDeviceID))
}

/// Something accepts the connection and says nothing, like a Mac that fell asleep. This takes the whole wait.
@Test(.timeLimit(.minutes(1)))
@MainActor
func aSilentMacIsUnreachable() async throws {
    let silent = try await FramedListener.listen()
    defer { silent.cancel() }
    let store = MemoryPairingKeyStore()
    let macID = FerryDeviceID()
    try store.set(Data(repeating: 7, count: 32), for: "peer.\(macID.rawValue.uuidString)")
    let link = FerryMacLink(
        macID: macID,
        endpoint: .hostPort(host: "127.0.0.1", port: silent.port),
        pairing: try FerryPairing(store: store),
        deviceName: "iPhone"
    )
    await link.connect()
    #expect(link.state == .failed(.unreachable))
    #expect(link.passcodePrompt == nil)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aMacThatRefusesTheKeyAsksForACodeAndSaysWhy() async throws {
    let mac = try LoopbackMac()
    let (link, viewer) = try await pairedLink(mac)
    try await mac.turnOff()
    try mac.pairing.unpair(viewer.localDeviceID)
    try await mac.turnOn()
    link.noteAdvertised(mac.advertisement)
    try await eventually(link, is: .needsPasscode)
    #expect(link.passcodePrompt == .storedKeyRejected)

    // The code is on the Mac's screen. Without the Mac there is nothing to type.
    link.noteAdvertised(nil)
    #expect(link.state == .failed(.unreachable))
    #expect(link.passcodePrompt == nil)

    await link.retry()
    #expect(link.passcodePrompt == .storedKeyRejected)
    await link.pair(mac.passcode)
    #expect(link.state == .connected)
}

/// The Mac knows this device, with another key. TLS reports that differently from an unknown device.
@Test(.timeLimit(.minutes(1)))
@MainActor
func aMacWithAnotherKeyForThisDeviceRefusesIt() async throws {
    let mac = try LoopbackMac()
    let viewerStore = MemoryPairingKeyStore()
    let viewer = try FerryPairing(store: viewerStore)
    try viewerStore.set(Data(repeating: 1, count: 32), for: "peer.\(mac.pairing.localDeviceID.rawValue.uuidString)")
    try mac.store.set(Data(repeating: 2, count: 32), for: "peer.\(viewer.localDeviceID.rawValue.uuidString)")
    try await mac.turnOn()
    let link = try mac.link(for: viewer)
    await link.connect()
    #expect(link.state == .needsPasscode)
    #expect(link.passcodePrompt == .storedKeyRejected)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aMacThatComesBackIsConnectedWithoutAsking() async throws {
    let mac = try LoopbackMac()
    let (link, _) = try await pairedLink(mac)
    try await mac.turnOff()
    link.noteAdvertised(nil)
    try await eventually(link, is: .failed(.unreachable))
    let before = mac.arrivals

    try await mac.turnOn()
    #expect(link.state == .failed(.unreachable))
    link.noteAdvertised(mac.advertisement)
    try await eventually(link, is: .connected)
    #expect(mac.arrivals == before + 1)

    // The same advertisement again is not news.
    link.noteAdvertised(mac.advertisement)
    #expect(link.state == .connected)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aDroppedConnectionIsOpenedAgainOnce() async throws {
    let mac = try LoopbackMac()
    let (_, viewer) = try await pairedLink(mac)
    // A new link, so the first one is not still checking its connection when this one drops.
    let link = try mac.link(for: viewer)
    link.noteAdvertised(mac.advertisement)
    await link.connect()
    try #require(link.state == .connected)
    let before = mac.arrivals
    mac.documents.disconnectAll()
    // The link is unreachable for only a moment, so the new arrival is what shows that it reconnected.
    let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    while mac.arrivals == before, ContinuousClock.now < deadline {
        try await Task.sleep(for: TestTiming.poll)
    }
    try await eventually(link, is: .connected)
    #expect(mac.arrivals == before + 1)

    mac.documents.disconnectAll()
    try await eventually(link, is: .failed(.unreachable))
    try await Task.sleep(for: .milliseconds(300))
    #expect(link.state == .failed(.unreachable))
    #expect(mac.arrivals == before + 1)

    await link.resume()
    #expect(link.state == .connected)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func aWrongCodeIsNotTheSameAsAMacThatWentAway() async throws {
    let mac = try LoopbackMac()
    try await mac.turnOn()
    let link = try mac.link(for: FerryPairing(store: MemoryPairingKeyStore()))
    await link.connect()
    #expect(link.passcodePrompt == .firstTime)
    await link.pair(try PairingPasscode(digits: "999999"))
    #expect(link.state == .needsPasscode)
    #expect(link.passcodePrompt == .wrongCode)

    try await mac.turnOff()
    await link.pair(mac.passcode)
    #expect(link.state == .failed(.unreachable))
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func anUnreachableLinkReleases() async throws {
    let mac = try LoopbackMac()
    try await mac.turnOn()
    weak var weakLink: FerryMacLink?
    do {
        let (link, _) = try await pairedLink(mac)
        weakLink = link
        try await mac.turnOff()
        link.noteAdvertised(nil)
        try await eventually(link, is: .failed(.unreachable))
    }
    #expect(weakLink == nil)
}

/// A zero byte ended the TLS identity early, so a device with one in its id could pair and never come back.
@Test(.timeLimit(.minutes(1)), arguments: [0, 7, 15])
@MainActor
func aDeviceIDWithAZeroByteIsStillRecognized(position: Int) async throws {
    var bytes = [UInt8](repeating: 0xAB, count: 16)
    bytes[position] = 0
    let id = FerryDeviceID(rawValue: bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) })
    let mac = try LoopbackMac()
    let store = MemoryPairingKeyStore()
    try store.set(Data(id.rawValue.uuidString.utf8), for: "device")
    let macID = mac.pairing.localDeviceID
    try store.set(Data(repeating: 1, count: 32), for: "peer.\(macID.rawValue.uuidString)")
    try mac.store.set(Data(repeating: 1, count: 32), for: "peer.\(id.rawValue.uuidString)")
    try await mac.turnOn()
    let link = try mac.link(for: FerryPairing(store: store))
    await link.connect()
    #expect(link.state == .connected)
}

/// Every other id is sent as it always was, so an earlier version on the other side still knows it.
@Test func anIDWithoutAZeroByteKeepsItsIdentity() {
    let id = FerryDeviceID(rawValue: UUID(uuidString: "ABABABAB-ABAB-4BAB-ABAB-ABABABABABAB")!)
    #expect(id.pskIdentity == id.identity)
}

@Test func onlyARefusedKeyCountsAsRejected() {
    let rejected: [OSStatus] = [errSSLUnknownPSKIdentity, errSSLPeerBadRecordMac, errSSLBadRecordMac]
    for status in rejected {
        #expect(HandshakeVerdict(waitingOn: .tls(status)) == .keyRejected)
    }
    for status in [errSSLClosedAbort, errSSLClosedGraceful, errSSLProtocol, errSSLConnectionRefused] {
        #expect(HandshakeVerdict(waitingOn: .tls(status)) == .unreachable)
    }
    #expect(HandshakeVerdict(waitingOn: .posix(.ECONNREFUSED)) == .unreachable)
    #expect(HandshakeVerdict(waitingOn: .posix(.ENETDOWN)) == .undecided)
    #expect(HandshakeVerdict(waitingOn: .dns(-65570)) == .undecided)
}

@Test func aPairedMacThatIsAwayIsStillListed() {
    let home = FerryDeviceID(), office = FerryDeviceID(), stranger = FerryDeviceID()
    let seen = DiscoveredMac(deviceID: stranger, name: "Stranger", endpoint: .hostPort(host: "127.0.0.1", port: 9))
    let rows = KnownMac.list(
        discovered: [seen],
        paired: [home, office],
        remembered: [office: RememberedMac(name: "Office"), home: RememberedMac(name: "Home"), stranger: RememberedMac(name: "x")]
    )
    #expect(rows.map(\.name) == ["Stranger", "Home", "Office"])
    #expect(rows.map(\.isPaired) == [false, true, true])
    #expect(rows.map { $0.discovered == nil } == [false, true, true])
}

@Test func aResetMacTakesThePlaceOfItsOldRowByInstallIDAndNotByName() {
    let old = FerryDeviceID(), install = UUID()
    let remembered = [old: RememberedMac(name: "MacBook Pro", installID: install)]
    func rows(installID: UUID?) -> [KnownMac] {
        KnownMac.list(
            discovered: [DiscoveredMac(
                deviceID: FerryDeviceID(), name: "MacBook Pro", endpoint: .hostPort(host: "127.0.0.1", port: 9), installID: installID
            )],
            paired: [old],
            remembered: remembered
        )
    }
    #expect(rows(installID: install).map(\.replaces) == [old])
    #expect(rows(installID: UUID()).map(\.replaces) == [nil, nil])
    #expect(rows(installID: nil).count == 2)
}

@Test func theInstallIDIsAdvertisedAndRememberedUntilUnpaired() throws {
    let id = FerryDeviceID(), install = UUID()
    let record = FerryService.record(deviceID: id, installID: install, run: "1")
    #expect(FerryService.deviceID(in: record) == id)
    #expect(FerryService.installID(in: record) == install)
    #expect(FerryService.installID(in: FerryService.record(deviceID: id)) == nil)

    let pairing = try FerryPairing(store: MemoryPairingKeyStore())
    try pairing.rememberInstallID(install, for: id)
    #expect(try pairing.installID(for: id) == install)
    try pairing.unpair(id)
    #expect(try pairing.installID(for: id) == nil)
}

/// Over Bonjour, which is how the app connects. Network.framework does not report a refused key for a name, so
/// loopback addresses alone do not show that a refusal is told from a Mac that is not there.
@Test(.timeLimit(.minutes(1)))
@MainActor
func aRefusalIsToldFromAnAbsentMacOverBonjour() async throws {
    let name = "MarkdownFerry test \(UUID().uuidString.prefix(8))"
    let mac = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "042815")
    let documents = FerryDocumentServer(registry: VendedDocumentRegistry())
    let advertiser = FerryAdvertiser(deviceID: mac.localDeviceID, serviceName: name)
    advertiser.makeParameters = { try? mac.listenerParameters(passcode: passcode) }
    advertiser.onConnection = { connection in
        Task { @MainActor in
            guard let admission = try? await mac.receive(connection) else { return connection.cancel() }
            switch admission {
            case .paired(let peer), .trusted(let peer): documents.serve(connection, peer: peer)
            }
        }
    }
    advertiser.start()
    let viewer = try FerryPairing(store: MemoryPairingKeyStore())
    let link = FerryMacLink(
        macID: mac.localDeviceID,
        endpoint: .service(name: name, type: FerryService.type, domain: "local.", interface: nil),
        pairing: viewer,
        deviceName: "iPhone"
    )
    await link.connect()
    await link.pair(try PairingPasscode(digits: "999999"))
    #expect(link.passcodePrompt == .wrongCode)
    await link.pair(passcode)
    #expect(link.state == .connected)

    advertiser.restart()
    await link.retry()
    #expect(link.state == .connected)

    try mac.unpair(viewer.localDeviceID)
    advertiser.restart()
    await link.retry()
    #expect(link.passcodePrompt == .storedKeyRejected)

    advertiser.stop()
    documents.disconnectAll()
    await link.retry()
    #expect(link.state == .failed(.unreachable))
}
