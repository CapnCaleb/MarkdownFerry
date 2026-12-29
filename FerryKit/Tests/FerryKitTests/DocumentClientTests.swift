import Foundation
import Network
import Testing
@testable import FerryKit

@Test(.timeLimit(.minutes(1)))
@MainActor
func clientListsFetchesAndAppliesNotices() async throws {
    let modifiedAt = Date(timeIntervalSince1970: 1_700_000_000)
    let registry = VendedDocumentRegistry()
    let source = ScriptedFileSource(markdown: "hello", modifiedAt: modifiedAt)
    let id = try registry.add(displayName: "Hello.md", locationHint: "Docs", source: source)
    let server = FerryDocumentServer(registry: registry)
    let heard = HeardName()
    server.onHello = { _, name in
        heard.name = name
    }
    let port = try await OpenListener.listen(plainParameters())
    defer {
        server.disconnectAll()
        port.cancel()
    }
    let clientConnection = NWConnection(
        host: "127.0.0.1",
        port: port.port,
        using: plainParameters()
    )
    let queue = DispatchQueue(label: "ferry.test.client.start")
    clientConnection.start(queue: queue)
    let serverConnection = try await port.accept()
    server.serve(serverConnection, peer: FerryDeviceID())

    let client = FerryDocumentClient(connection: clientConnection, deviceName: "  iPhone \n")
    let notices = NoticeLog()
    client.onNotice = { notices.items.append($0) }
    defer { client.close() }

    try await client.start()
    #expect(heard.name == "iPhone")
    #expect(client.listings == [
        DocumentListing(
            id: id,
            displayName: "Hello.md",
            contentHash: ContentHash(of: "hello"),
            modifiedAt: modifiedAt
        ),
    ])

    let secondSource = ScriptedFileSource(markdown: "second", modifiedAt: modifiedAt)
    let secondID = try registry.add(displayName: "Second.md", locationHint: "Docs", source: secondSource)
    let added = try await notices.wait(for: 1)
    #expect(added == [
        .added(
            DocumentListing(
                id: secondID,
                displayName: "Second.md",
                contentHash: ContentHash(of: "second"),
                modifiedAt: modifiedAt
            )
        ),
    ])
    #expect(client.listings.map(\.id) == [id, secondID])

    let first = try await client.fetch(id)
    #expect(first.markdown == "hello")

    let editedAt = Date(timeIntervalSince1970: 1_700_000_500)
    source.set(markdown: "edited", modifiedAt: editedAt, notify: true)
    let changed = try await notices.wait(for: 2)
    #expect(changed.last == .changed(
        DocumentListing(id: id, displayName: "Hello.md", contentHash: ContentHash(of: "edited"), modifiedAt: editedAt)
    ))
    #expect(client.listings.map(\.modifiedAt) == [editedAt, modifiedAt])
    #expect(client.listings.map(\.contentHash) == [ContentHash(of: "edited"), ContentHash(of: "second")])

    let second = try await client.fetch(id)
    #expect(second.markdown == "edited")

    #expect(registry.remove(id))
    let both = try await notices.wait(for: 3)
    #expect(both.last == .removed(id: id))
    #expect(client.listings.map(\.id) == [secondID])
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func trustedClientFetchesWithoutAnotherPasscode() async throws {
    let serverPairing = try FerryPairing(store: MemoryPairingKeyStore())
    let clientPairing = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "042815")
    try await exchange(server: serverPairing, client: clientPairing, passcode: passcode)

    let registry = VendedDocumentRegistry()
    let source = ScriptedFileSource(markdown: "trusted", modifiedAt: Date(timeIntervalSince1970: 1_700_000_000))
    let id = try registry.add(displayName: "Trusted.md", locationHint: "Docs", source: source)
    let documents = FerryDocumentServer(registry: registry)
    let port = try await OpenListener.listen(loopback(try serverPairing.listenerParameters(passcode: passcode)))
    defer {
        documents.disconnectAll()
        port.cancel()
    }
    let serverTask = Task {
        let connection = try await port.accept()
        let admission = try await serverPairing.receive(connection)
        documents.serve(connection, peer: peerID(admission))
        return admission
    }
    let clientConnection = NWConnection(
        host: "127.0.0.1",
        port: port.port,
        using: loopback(try clientPairing.trustedParameters(for: serverPairing.localDeviceID))
    )
    let client: FerryDocumentClient
    do {
        try await clientPairing.connectTrusted(on: clientConnection)
        let admission = try await serverTask.value
        #expect(admission == .trusted(clientPairing.localDeviceID))
        client = FerryDocumentClient(connection: clientConnection, deviceName: "iPhone")
    } catch {
        clientConnection.cancel()
        serverTask.cancel()
        throw error
    }
    defer { client.close() }
    try await client.start()
    let body = try await client.fetch(id)
    #expect(body.markdown == "trusted")
}

@Test
@MainActor
func unpairedMacAsksForThePasscodeWithoutConnecting() async throws {
    let pairing = try FerryPairing(store: MemoryPairingKeyStore())
    let link = FerryMacLink(
        macID: FerryDeviceID(),
        endpoint: .hostPort(host: "127.0.0.1", port: 9),
        pairing: pairing,
        deviceName: "iPhone"
    )
    await link.connect()
    #expect(link.state == .needsPasscode)
    #expect(link.passcodePrompt == .firstTime)
    #expect(link.listings.isEmpty)
    #expect(link.hasStoredKey == false)
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func documentClientReleasesWhileReading() async throws {
    let registry = VendedDocumentRegistry()
    let server = FerryDocumentServer(registry: registry)
    let port = try await OpenListener.listen(plainParameters())
    defer {
        server.disconnectAll()
        port.cancel()
    }
    let clientConnection = NWConnection(
        host: "127.0.0.1",
        port: port.port,
        using: plainParameters()
    )
    weak var weakClient: FerryDocumentClient?
    do {
        let client = FerryDocumentClient(connection: clientConnection, deviceName: "iPhone")
        weakClient = client
        async let startup: Void = client.start()
        let accepted = try await port.accept()
        server.serve(accepted, peer: FerryDeviceID())
        try await startup
        #expect(client.listings.isEmpty)
    }
    #expect(weakClient == nil)
}

@Test
@MainActor
func macLinkReleasesAfterItAsksForAPasscode() async throws {
    weak var weakLink: FerryMacLink?
    do {
        let pairing = try FerryPairing(store: MemoryPairingKeyStore())
        let link = FerryMacLink(
            macID: FerryDeviceID(),
            endpoint: .hostPort(host: "127.0.0.1", port: 9),
            pairing: pairing,
            deviceName: "iPhone"
        )
        weakLink = link
        await link.connect()
        #expect(link.state == .needsPasscode)
    }
    #expect(weakLink == nil)
}

@Test
@MainActor
func documentClientReleasesWithoutASession() {
    weak var weakClient: FerryDocumentClient?
    do {
        let connection = NWConnection(host: "127.0.0.1", port: 9, using: FerryTransport.parameters())
        let client = FerryDocumentClient(connection: connection, deviceName: "iPhone")
        weakClient = client
    }
    #expect(weakClient == nil)
}

@Test
@MainActor
func macLinkReleasesWhenIdle() throws {
    weak var weakLink: FerryMacLink?
    do {
        let pairing = try FerryPairing(store: MemoryPairingKeyStore())
        let link = FerryMacLink(
            macID: FerryDeviceID(),
            endpoint: .hostPort(host: "127.0.0.1", port: 9),
            pairing: pairing,
            deviceName: "iPhone"
        )
        weakLink = link
    }
    #expect(weakLink == nil)
}

@MainActor
private final class HeardName {
    var name: String?
}

@MainActor
private final class NoticeLog {
    var items: [FerryDocumentNotice] = []

    func wait(for count: Int) async throws -> [FerryDocumentNotice] {
        let deadline = ContinuousClock.now.advanced(by: TestTiming.message)
        while items.count < count {
            if ContinuousClock.now >= deadline {
                throw TimedOut()
            }
            try await Task.sleep(for: TestTiming.poll)
        }
        return items
    }
}

private func exchange(server: FerryPairing, client: FerryPairing, passcode: PairingPasscode) async throws {
    let port = try await OpenListener.listen(loopback(try server.listenerParameters(passcode: passcode)))
    let serverTask = Task {
        let connection = try await port.accept()
        let admission = try await server.receive(connection)
        connection.cancel()
        return admission
    }
    let clientConnection = NWConnection(
        host: "127.0.0.1",
        port: port.port,
        using: loopback(try client.passcodeParameters(passcode))
    )
    do {
        let peer = try await client.provePasscode(on: clientConnection)
        clientConnection.cancel()
        let admission = try await serverTask.value
        port.cancel()
        #expect(admission == .paired(client.localDeviceID))
        #expect(peer == server.localDeviceID)
    } catch {
        clientConnection.cancel()
        serverTask.cancel()
        port.cancel()
        throw error
    }
}

private func peerID(_ admission: FerryAdmission) -> FerryDeviceID {
    switch admission {
    case .paired(let id), .trusted(let id):
        id
    }
}

private func loopback(_ parameters: NWParameters) -> NWParameters {
    parameters.allowLocalEndpointReuse = true
    parameters.requiredInterfaceType = .loopback
    return parameters
}

private func plainParameters() -> NWParameters {
    loopback(FerryTransport.parameters())
}

/// A loopback listener that hands back the first accepted connection.
private final class OpenListener: Sendable {
    let listener: NWListener
    let port: NWEndpoint.Port
    private let acceptGate: Gate<NWConnection>

    static func listen(_ parameters: NWParameters) async throws -> OpenListener {
        let listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionLimit = 1
        let portGate = Gate<NWEndpoint.Port>()
        let acceptGate = Gate<NWConnection>()
        let queue = DispatchQueue(label: "ferry.test.client.listen")
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if let port = listener.port {
                    portGate.succeed(port)
                } else {
                    portGate.fail(PairError.missingPort)
                }
            case .failed(let error):
                portGate.fail(error)
            case .setup, .waiting, .cancelled:
                break
            @unknown default:
                break
            }
        }
        listener.newConnectionHandler = { connection in
            if !acceptGate.claim(connection) {
                connection.cancel()
            }
        }
        listener.start(queue: queue)
        do {
            let port = try await portGate.wait(within: TestTiming.ready)
            return OpenListener(listener: listener, port: port, acceptGate: acceptGate)
        } catch {
            listener.cancel()
            throw error
        }
    }

    private init(listener: NWListener, port: NWEndpoint.Port, acceptGate: Gate<NWConnection>) {
        self.listener = listener
        self.port = port
        self.acceptGate = acceptGate
    }

    func accept() async throws -> NWConnection {
        try await acceptGate.wait(within: TestTiming.ready)
    }

    func cancel() {
        listener.cancel()
    }
}
