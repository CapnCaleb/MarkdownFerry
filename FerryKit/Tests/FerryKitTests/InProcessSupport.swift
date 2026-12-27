import Foundation
import Network
import Synchronization
@testable import FerryKit

struct TimedOut: Error, Equatable {}

enum TestTiming {
    static let poll: Duration = .milliseconds(10)
    static let partialRead: Duration = .milliseconds(150)
    static let message: Duration = .seconds(2)
    static let ready: Duration = .seconds(3)
}

/// One-shot result the listener callbacks can publish before the test waits.
final class Gate<T: Sendable>: Sendable {
    private struct State {
        var result: Result<T, any Error>?
    }

    private let state = Mutex(State())

    func succeed(_ value: T) {
        state.withLock { state in
            guard state.result == nil else { return }
            state.result = .success(value)
        }
    }

    @discardableResult
    func claim(_ value: T) -> Bool {
        state.withLock { state in
            guard state.result == nil else { return false }
            state.result = .success(value)
            return true
        }
    }

    func fail(_ error: any Error) {
        state.withLock { state in
            guard state.result == nil else { return }
            state.result = .failure(error)
        }
    }

    func wait(within duration: Duration) async throws -> T {
        let deadline = ContinuousClock.now.advanced(by: duration)
        while true {
            if let result = state.withLock({ $0.result }) {
                return try result.get()
            }
            if ContinuousClock.now >= deadline {
                throw TimedOut()
            }
            try await Task.sleep(for: TestTiming.poll)
        }
    }
}

enum PairError: Error {
    case missingPort
}

/// Listener and two framed connections on loopback.
final class InProcessPair: Sendable {
    let listener: NWListener
    let server: FerryConnection
    let client: FerryConnection

    private init(listener: NWListener, server: FerryConnection, client: FerryConnection) {
        self.listener = listener
        self.server = server
        self.client = client
    }

    static func make() async throws -> InProcessPair {
        let parameters = loopbackParameters()
        let listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionLimit = 1
        let portGate = Gate<NWEndpoint.Port>()
        let acceptGate = Gate<NWConnection>()
        let queue = DispatchQueue(label: "ferry.test.listener")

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
                parameters: loopbackParameters()
            )
            client.start()
            let accepted = try await acceptGate.wait(within: TestTiming.ready)
            let server = FerryConnection(accepted: accepted)
            server.start()
            return InProcessPair(listener: listener, server: server, client: client)
        } catch {
            listener.cancel()
            throw error
        }
    }

    func cancel() {
        client.cancel()
        server.cancel()
        listener.cancel()
    }

    deinit {
        listener.cancel()
    }
}

/// Framed listener for tests that write raw frames from the other side.
final class FramedListener: Sendable {
    let listener: NWListener
    let port: NWEndpoint.Port
    private let acceptGate: Gate<NWConnection>

    static func listen() async throws -> FramedListener {
        let parameters = loopbackParameters()
        let listener = try NWListener(using: parameters, on: .any)
        listener.newConnectionLimit = 1
        let portGate = Gate<NWEndpoint.Port>()
        let acceptGate = Gate<NWConnection>()
        let queue = DispatchQueue(label: "ferry.test.framed")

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
            return FramedListener(listener: listener, port: port, acceptGate: acceptGate)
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

    func accept() async throws -> FerryConnection {
        let connection = try await acceptGate.wait(within: TestTiming.ready)
        let ferry = FerryConnection(accepted: connection)
        ferry.start()
        return ferry
    }

    func cancel() {
        listener.cancel()
    }

    deinit {
        listener.cancel()
    }
}

/// TCP socket with no ferry framer, so a test can write length prefixes itself.
final class RawSocket: Sendable {
    let connection: NWConnection
    private let queue = DispatchQueue(label: "ferry.test.raw")

    init(port: NWEndpoint.Port) {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.requiredInterfaceType = .loopback
        connection = NWConnection(host: "127.0.0.1", port: port, using: parameters)
    }

    func start() async throws {
        let gate = Gate<Void>()
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                gate.succeed(())
            case .failed(let error):
                gate.fail(error)
            case .setup, .waiting, .preparing, .cancelled:
                break
            @unknown default:
                break
            }
        }
        connection.start(queue: queue)
        try await gate.wait(within: TestTiming.ready)
    }

    func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            })
        }
    }

    func cancel() {
        connection.cancel()
    }
}

/// Messages delivered to one framed connection.
final class Inbox: Sendable {
    private struct State {
        var messages: [FerryMessage] = []
        var failure: (any Error)?
        var ended = false
    }

    /// `Mutex` cannot move, so it stays in this box and the read loop borrows the box.
    private final class Store: Sendable {
        let state = Mutex(State())
    }

    private let store: Store
    private let task: Task<Void, Never>

    init(connection: FerryConnection) {
        let store = Store()
        self.store = store
        task = Task {
            do {
                for try await message in connection.messages {
                    store.state.withLock { state in
                        guard !state.ended else { return }
                        state.messages.append(message)
                    }
                }
                store.state.withLock { state in
                    guard !state.ended else { return }
                    state.ended = true
                }
            } catch {
                store.state.withLock { state in
                    guard !state.ended else { return }
                    state.ended = true
                    state.failure = error
                }
            }
        }
    }

    func receivedCount() -> Int {
        store.state.withLock { $0.messages.count }
    }

    func terminalError() -> (any Error)? {
        store.state.withLock { $0.failure }
    }

    func next(within duration: Duration) async throws -> FerryMessage {
        let deadline = ContinuousClock.now.advanced(by: duration)
        while true {
            if let message = pop() {
                return message
            }
            let status = store.state.withLock { (failure: $0.failure, ended: $0.ended) }
            if let failure = status.failure {
                throw failure
            }
            if status.ended {
                throw FerryProtocolError.connectionClosed
            }
            if ContinuousClock.now >= deadline {
                throw TimedOut()
            }
            try await Task.sleep(for: TestTiming.poll)
        }
    }

    deinit {
        task.cancel()
    }

    private func pop() -> FerryMessage? {
        store.state.withLock { state in
            guard !state.messages.isEmpty else { return nil }
            return state.messages.removeFirst()
        }
    }
}

private func loopbackParameters() -> NWParameters {
    let parameters = FerryTransport.parameters()
    parameters.allowLocalEndpointReuse = true
    parameters.requiredInterfaceType = .loopback
    return parameters
}
