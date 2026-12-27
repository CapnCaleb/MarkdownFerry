import Foundation
import Network
import Testing
@testable import FerryKit

@Test func deviceNameIsStoredBesideTheKeyAndClearedOnUnpair() throws {
    let pairing = try FerryPairing(store: MemoryPairingKeyStore())
    let peer = FerryDeviceID()
    #expect(try pairing.deviceName(for: peer) == nil)
    try pairing.rememberDeviceName("  Caleb’s iPhone \n", for: peer)
    #expect(try pairing.deviceName(for: peer) == "Caleb’s iPhone")
    let long = String(repeating: "n", count: FerryDeviceName.maximumCharacterCount + 8)
    try pairing.rememberDeviceName(long, for: peer)
    #expect(try pairing.deviceName(for: peer)?.count == FerryDeviceName.maximumCharacterCount)
    try pairing.rememberDeviceName("   ", for: peer)
    #expect(try pairing.deviceName(for: peer)?.count == FerryDeviceName.maximumCharacterCount)
    try pairing.unpair(peer)
    #expect(try pairing.deviceName(for: peer) == nil)
    #expect(try pairing.isPaired(with: peer) == false)
}

@Test(.timeLimit(.minutes(1)))
func rightPasscodePairsAndWrongPasscodeFails() async throws {
    let server = try FerryPairing(store: MemoryPairingKeyStore())
    let client = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "042815")
    let wrong = try PairingPasscode(digits: "042816")

    let paired = try await exchangePasscode(server: server, client: client, passcode: passcode)
    paired.cancel()
    #expect(paired.admission == .paired(client.localDeviceID))
    #expect(paired.peer == server.localDeviceID)
    let serverKey = try server.sharedKey(for: client.localDeviceID)
    let clientKey = try client.sharedKey(for: server.localDeviceID)
    #expect(keyBytes(serverKey) == keyBytes(clientKey))
    #expect(Set(try server.trustedDeviceIDs()) == [client.localDeviceID])
    #expect(Set(try client.trustedDeviceIDs()) == [server.localDeviceID])

    try await expectHandshakeFailure(
        server: server,
        portPasscode: passcode,
        connect: { port in
            let connection = NWConnection(
                host: "127.0.0.1",
                port: port,
                using: loopback(try client.passcodeParameters(wrong))
            )
            do {
                try await client.provePasscode(on: connection)
                connection.cancel()
            } catch {
                connection.cancel()
                throw error
            }
        }
    )
    let kept = try server.sharedKey(for: client.localDeviceID)
    #expect(kept != nil)
    #expect(Set(try client.trustedDeviceIDs()) == [server.localDeviceID])
}

@Test(.timeLimit(.minutes(1)))
func storedKeyReconnectsWithoutThePasscode() async throws {
    let server = try FerryPairing(store: MemoryPairingKeyStore())
    let client = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "100001")
    let paired = try await exchangePasscode(server: server, client: client, passcode: passcode)
    paired.cancel()

    let delivered = try await deliverHello(server: server, client: client, passcode: passcode)
    #expect(delivered == .hello())
}

@Test(.timeLimit(.minutes(1)))
func unpairForcesRePair() async throws {
    let server = try FerryPairing(store: MemoryPairingKeyStore())
    let client = try FerryPairing(store: MemoryPairingKeyStore())
    let passcode = try PairingPasscode(digits: "200002")
    let paired = try await exchangePasscode(server: server, client: client, passcode: passcode)
    paired.cancel()
    let firstKey = try #require(keyBytes(try server.sharedKey(for: client.localDeviceID)))

    let delivered = try await deliverHello(server: server, client: client, passcode: passcode)
    #expect(delivered == .hello())

    try server.unpair(client.localDeviceID)
    #expect(try server.sharedKey(for: client.localDeviceID) == nil)
    #expect(try client.trustedParameters(for: server.localDeviceID).includePeerToPeer)

    try await expectHandshakeFailure(
        server: server,
        portPasscode: passcode,
        connect: { port in
            let connection = NWConnection(
                host: "127.0.0.1",
                port: port,
                using: loopback(try client.trustedParameters(for: server.localDeviceID))
            )
            do {
                try await PairingChannelWait.ready(connection)
                connection.cancel()
            } catch {
                connection.cancel()
                throw error
            }
        }
    )

    let again = try await exchangePasscode(server: server, client: client, passcode: passcode)
    again.cancel()
    let secondKey = try #require(keyBytes(try server.sharedKey(for: client.localDeviceID)))
    #expect(secondKey != firstKey)
    let redelivered = try await deliverHello(server: server, client: client, passcode: passcode)
    #expect(redelivered == .hello())

    try client.unpair(server.localDeviceID)
    #expect(throws: PairingError.notPaired) {
        try client.trustedParameters(for: server.localDeviceID)
    }
}

private struct PasscodeExchange: Sendable {
    let admission: FerryAdmission
    let peer: FerryDeviceID
    let serverConnection: NWConnection
    let clientConnection: NWConnection
    let port: PairingPort

    func cancel() {
        serverConnection.cancel()
        clientConnection.cancel()
        port.cancel()
    }
}

private func exchangePasscode(
    server: FerryPairing,
    client: FerryPairing,
    passcode: PairingPasscode
) async throws -> PasscodeExchange {
    let port = try await PairingPort.listen(loopback(try server.listenerParameters(passcode: passcode)))
    let serverTask = Task {
        let connection = try await port.accept()
        let admission = try await server.receive(connection)
        return (connection, admission)
    }
    let clientConnection = NWConnection(
        host: "127.0.0.1",
        port: port.port,
        using: loopback(try client.passcodeParameters(passcode))
    )
    do {
        let peer = try await client.provePasscode(on: clientConnection)
        let (serverConnection, admission) = try await serverTask.value
        return PasscodeExchange(
            admission: admission,
            peer: peer,
            serverConnection: serverConnection,
            clientConnection: clientConnection,
            port: port
        )
    } catch {
        clientConnection.cancel()
        serverTask.cancel()
        port.cancel()
        throw error
    }
}

private func deliverHello(
    server: FerryPairing,
    client: FerryPairing,
    passcode: PairingPasscode
) async throws -> FerryMessage {
    let port = try await PairingPort.listen(loopback(try server.listenerParameters(passcode: passcode)))
    defer { port.cancel() }
    let serverTask = Task {
        let connection = try await port.accept()
        let admission = try await server.receive(connection)
        return (connection, admission)
    }
    let ferry = FerryConnection(
        to: .hostPort(host: "127.0.0.1", port: port.port),
        parameters: loopback(try client.trustedParameters(for: server.localDeviceID))
    )
    defer { ferry.cancel() }
    try await ferry.send(.hello())
    let (serverConnection, admission) = try await serverTask.value
    defer { serverConnection.cancel() }
    #expect(admission == .trusted(client.localDeviceID))
    let inbox = Inbox(connection: FerryConnection(accepted: serverConnection))
    return try await inbox.next(within: TestTiming.message)
}

private func expectHandshakeFailure(
    server: FerryPairing,
    portPasscode: PairingPasscode,
    connect: (NWEndpoint.Port) async throws -> Void
) async throws {
    let port = try await PairingPort.listen(loopback(try server.listenerParameters(passcode: portPasscode)))
    defer { port.cancel() }
    let serverSide = Task {
        let connection = try await port.accept()
        defer { connection.cancel() }
        _ = try await server.receive(connection)
    }
    await #expect(throws: PairingError.handshakeFailed) {
        try await connect(port.port)
    }
    await #expect(throws: PairingError.handshakeFailed) {
        try await serverSide.value
    }
}

private func loopback(_ parameters: NWParameters) -> NWParameters {
    parameters.allowLocalEndpointReuse = true
    parameters.requiredInterfaceType = .loopback
    return parameters
}

/// Waits until a connection the caller started... no: starts the connection and waits until ready or failed.
/// Used when the pairing transcript must not run, so a TLS failure is the result.
private enum PairingChannelWait {
    static func ready(_ connection: NWConnection) async throws {
        let gate = Gate<Void>()
        let queue = DispatchQueue(label: "ferry.test.tls")
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                gate.succeed(())
            case .failed, .cancelled:
                gate.fail(PairingError.handshakeFailed)
            case .waiting(let error):
                if case .tls = error {
                    gate.fail(PairingError.handshakeFailed)
                }
            case .setup, .preparing:
                break
            @unknown default:
                break
            }
        }
        connection.start(queue: queue)
        try await gate.wait(within: TestTiming.ready)
    }
}

private final class PairingPort: Sendable {
    let listener: NWListener
    let port: NWEndpoint.Port
    private let acceptGate: Gate<NWConnection>

    static func listen(_ parameters: NWParameters) async throws -> PairingPort {
        let listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionLimit = 1
        let portGate = Gate<NWEndpoint.Port>()
        let acceptGate = Gate<NWConnection>()
        let queue = DispatchQueue(label: "ferry.test.pair")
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
            return PairingPort(listener: listener, port: port, acceptGate: acceptGate)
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

    deinit {
        listener.cancel()
    }
}
