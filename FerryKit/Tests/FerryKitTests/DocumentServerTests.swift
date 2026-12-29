import Foundation
import Network
import Testing
@testable import FerryKit

@Test(.timeLimit(.minutes(1)))
@MainActor
func serverListsFetchesAndPushesOnOneConnection() async throws {
    let registry = VendedDocumentRegistry()
    let source = ScriptedFileSource(markdown: "hello", modifiedAt: fixedServerDate)
    let id = try registry.add(displayName: "Hello.md", locationHint: "Docs", source: source)
    let server = FerryDocumentServer(registry: registry)
    let pair = try await OpenedPair.make()
    defer {
        server.disconnectAll()
        pair.cancel()
    }
    let peer = FerryDeviceID()
    server.serve(pair.serverConnection, peer: peer)
    let inbox = Inbox(connection: pair.client)

    try await pair.client.send(.listDocuments)
    let tooSoon = try await inbox.next(within: TestTiming.message)
    #expect(tooSoon == .error(.malformedMessage))

    try await pair.client.send(.hello())
    try await pair.client.send(.listDocuments)
    let listed = try await inbox.next(within: TestTiming.message)
    #expect(listed == .documentList([
        DocumentListing(
            id: id,
            displayName: "Hello.md",
            contentHash: ContentHash(of: "hello"),
            modifiedAt: fixedServerDate
        ),
    ]))

    let extra = ScriptedFileSource(markdown: "extra", modifiedAt: fixedServerDate)
    let extraID = try registry.add(displayName: "Extra.md", locationHint: "Docs", source: extra)
    let added = try await inbox.next(within: TestTiming.message)
    #expect(added == .documentAdded(DocumentListing(
        id: extraID,
        displayName: "Extra.md",
        contentHash: ContentHash(of: "extra"),
        modifiedAt: fixedServerDate
    )))

    try await pair.client.send(.fetchDocument(id: id))
    let fetched = try await inbox.next(within: TestTiming.message)
    #expect(fetched == .document(DocumentBody(id: id, displayName: "Hello.md", markdown: "hello")))

    source.set(markdown: "edited", modifiedAt: fixedServerDate, notify: false)
    try await pair.client.send(.fetchDocument(id: id))
    let reread = try await inbox.next(within: TestTiming.message)
    #expect(reread == .document(DocumentBody(id: id, displayName: "Hello.md", markdown: "edited")))

    try await pair.client.send(.fetchDocument(id: DocumentID()))
    let missing = try await inbox.next(within: TestTiming.message)
    #expect(missing == .error(.notFound))

    source.set(markdown: "pushed", modifiedAt: fixedServerDate, notify: true)
    let changed = try await inbox.next(within: TestTiming.message)
    #expect(changed == .documentChanged(DocumentListing(
        id: id,
        displayName: "Hello.md",
        contentHash: ContentHash(of: "pushed"),
        modifiedAt: fixedServerDate
    )))

    #expect(registry.remove(id))
    let removed = try await inbox.next(within: TestTiming.message)
    #expect(removed == .documentRemoved(id: id))

    try await pair.client.send(.listDocuments)
    let remaining = try await inbox.next(within: TestTiming.message)
    #expect(remaining == .documentList([
        DocumentListing(
            id: extraID,
            displayName: "Extra.md",
            contentHash: ContentHash(of: "extra"),
            modifiedAt: fixedServerDate
        ),
    ]))

    try await pair.client.send(.documentAdded(DocumentListing(
        id: DocumentID(),
        displayName: "Nope.md",
        contentHash: ContentHash(of: "nope"),
        modifiedAt: fixedServerDate
    )))
    let rejected = try await inbox.next(within: TestTiming.message)
    #expect(rejected == .error(.malformedMessage))
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func serverReportsTheHelloName() async throws {
    let server = FerryDocumentServer(registry: VendedDocumentRegistry())
    let pair = try await OpenedPair.make()
    defer {
        server.disconnectAll()
        pair.cancel()
    }
    let peer = FerryDeviceID()
    let box = HelloName()
    server.onHello = { id, name in
        box.peer = id
        box.name = name
    }
    server.serve(pair.serverConnection, peer: peer)
    let inbox = Inbox(connection: pair.client)
    try await pair.client.send(.hello(protocolVersion: FerryProtocol.version, deviceName: "   "))
    try await pair.client.send(.listDocuments)
    _ = try await inbox.next(within: TestTiming.message)
    #expect(box.name == nil)

    try await pair.client.send(.hello(protocolVersion: FerryProtocol.version, deviceName: "  Reader \n"))
    try await pair.client.send(.listDocuments)
    _ = try await inbox.next(within: TestTiming.message)
    #expect(box.peer == peer)
    #expect(box.name == "Reader")
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func serverRefusesAnotherProtocolVersion() async throws {
    let server = FerryDocumentServer(registry: VendedDocumentRegistry())
    let pair = try await OpenedPair.make()
    defer {
        server.disconnectAll()
        pair.cancel()
    }
    server.serve(pair.serverConnection, peer: FerryDeviceID())
    let inbox = Inbox(connection: pair.client)
    try await pair.client.send(.hello(protocolVersion: 0, deviceName: ""))
    let reply = try await inbox.next(within: TestTiming.message)
    #expect(reply == .error(.unsupportedVersion))
    await #expect(throws: FerryProtocolError.connectionClosed) {
        try await inbox.next(within: TestTiming.message)
    }
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func serverRejectsADocumentThatDoesNotFit() async throws {
    let registry = VendedDocumentRegistry()
    let markdown = String(repeating: "a", count: FerryFrame.maximumPayloadBytes)
    let source = ScriptedFileSource(markdown: markdown, modifiedAt: fixedServerDate)
    let id = try registry.add(displayName: "Huge.md", locationHint: "Docs", source: source)
    let server = FerryDocumentServer(registry: registry)
    let pair = try await OpenedPair.make()
    defer {
        server.disconnectAll()
        pair.cancel()
    }
    server.serve(pair.serverConnection, peer: FerryDeviceID())
    let inbox = Inbox(connection: pair.client)
    try await pair.client.send(.hello())
    try await pair.client.send(.fetchDocument(id: id))
    let reply = try await inbox.next(within: TestTiming.message)
    #expect(reply == .error(.frameTooLarge))
    try await pair.client.send(.listDocuments)
    let listed = try await inbox.next(within: TestTiming.message)
    guard case .documentList(let rows) = listed else {
        Issue.record("Expected a document list, got \(listed)")
        return
    }
    #expect(rows.map(\.id) == [id])
    #expect(rows.map(\.contentHash) == [ContentHash(of: markdown)])
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func pairedConnectionStaysOpenForAFetch() async throws {
    let serverPairing = try FerryPairing(store: MemoryPairingKeyStore())
    let clientPairing = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "042815")
    let parameters = tlsLoopback(try serverPairing.listenerParameters(passcode: passcode))
    let port = try await OneShotListener.listen(parameters)
    defer { port.cancel() }

    let registry = VendedDocumentRegistry()
    let source = ScriptedFileSource(markdown: "paired", modifiedAt: fixedServerDate)
    let id = try registry.add(displayName: "Paired.md", locationHint: "Docs", source: source)
    let documents = FerryDocumentServer(registry: registry)

    let serverTask = Task {
        let connection = try await port.accept()
        let admission = try await serverPairing.receive(connection)
        documents.serve(connection, peer: admission.deviceID)
        return admission
    }
    let clientConnection = NWConnection(
        host: "127.0.0.1",
        port: port.port,
        using: tlsLoopback(try clientPairing.passcodeParameters(passcode))
    )
    do {
        let serverID = try await clientPairing.provePasscode(on: clientConnection)
        let admission = try await serverTask.value
        #expect(admission == .paired(clientPairing.localDeviceID))
        #expect(serverID == serverPairing.localDeviceID)

        let client = FerryConnection(accepted: clientConnection)
        defer { client.cancel() }
        let inbox = Inbox(connection: client)
        try await client.send(.hello())
        try await client.send(.fetchDocument(id: id))
        let fetched = try await inbox.next(within: TestTiming.message)
        #expect(fetched == .document(DocumentBody(id: id, displayName: "Paired.md", markdown: "paired")))
        documents.disconnectAll()
    } catch {
        clientConnection.cancel()
        serverTask.cancel()
        throw error
    }
}

@Test(.timeLimit(.minutes(1)))
@MainActor
func documentServerReleasesWhileServing() async throws {
    let pair = try await OpenedPair.make()
    defer { pair.cancel() }
    weak var weakServer: FerryDocumentServer?
    do {
        let registry = VendedDocumentRegistry()
        let server = FerryDocumentServer(registry: registry)
        weakServer = server
        server.serve(pair.serverConnection, peer: FerryDeviceID())
        try await pair.client.send(.hello())
        try await Task.sleep(for: TestTiming.poll)
    }
    #expect(weakServer == nil)
}

@Test
@MainActor
func documentServerReleases() {
    weak var weakServer: FerryDocumentServer?
    do {
        let registry = VendedDocumentRegistry()
        let server = FerryDocumentServer(registry: registry)
        weakServer = server
    }
    #expect(weakServer == nil)
}

private let fixedServerDate = Date(timeIntervalSince1970: 1_700_000_000)

@MainActor
private final class HelloName {
    var peer: FerryDeviceID?
    var name: String?
}

private func plainLoopback() -> NWParameters {
    let parameters = FerryTransport.parameters()
    parameters.allowLocalEndpointReuse = true
    parameters.requiredInterfaceType = .loopback
    return parameters
}

private func tlsLoopback(_ parameters: NWParameters) -> NWParameters {
    parameters.allowLocalEndpointReuse = true
    parameters.requiredInterfaceType = .loopback
    return parameters
}

private final class OpenedPair: Sendable {
    let listener: NWListener
    let serverConnection: NWConnection
    let client: FerryConnection

    static func make() async throws -> OpenedPair {
        let listener = try NWListener(using: plainLoopback(), on: .any)
        listener.newConnectionLimit = 1
        let portGate = Gate<NWEndpoint.Port>()
        let acceptGate = Gate<NWConnection>()
        let queue = DispatchQueue(label: "ferry.test.documents")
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
            let client = FerryConnection(
                to: .hostPort(host: "127.0.0.1", port: port),
                parameters: plainLoopback()
            )
            client.start()
            let accepted = try await acceptGate.wait(within: TestTiming.ready)
            return OpenedPair(listener: listener, serverConnection: accepted, client: client)
        } catch {
            listener.cancel()
            throw error
        }
    }

    private init(listener: NWListener, serverConnection: NWConnection, client: FerryConnection) {
        self.listener = listener
        self.serverConnection = serverConnection
        self.client = client
    }

    func cancel() {
        client.cancel()
        serverConnection.cancel()
        listener.cancel()
    }
}

extension FerryAdmission {
    fileprivate var deviceID: FerryDeviceID {
        switch self {
        case .paired(let id), .trusted(let id):
            id
        }
    }
}

/// One TLS or TCP listener that hands back the first accepted connection.
private final class OneShotListener: Sendable {
    let listener: NWListener
    let port: NWEndpoint.Port
    private let acceptGate: Gate<NWConnection>

    static func listen(_ parameters: NWParameters) async throws -> OneShotListener {
        let listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionLimit = 1
        let portGate = Gate<NWEndpoint.Port>()
        let acceptGate = Gate<NWConnection>()
        let queue = DispatchQueue(label: "ferry.test.documents.tls")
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
            return OneShotListener(listener: listener, port: port, acceptGate: acceptGate)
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
