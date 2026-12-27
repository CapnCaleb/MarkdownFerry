import Foundation
import Network
import Synchronization

/// Sends and receives ``FerryMessage`` values on one ``NWConnection``.
///
/// The connection does not discover peers, pair, or negotiate TLS. Pass parameters from
/// ``FerryTransport/parameters(base:)``. Step 3 supplies a TLS base and leaves this type alone.
///
/// `messages` is a single consumer. A second iterator reads from the same stream.
public final class FerryConnection: Sendable {
    private let connection: NWConnection
    private let continuation: AsyncThrowingStream<FerryMessage, any Error>.Continuation
    private let incoming: FerryIncomingMessages
    private let queue: DispatchQueue
    private let lifetime = Mutex(Lifetime.idle)

    /// Outbound connection. `parameters` must already include the ferry framer.
    public convenience init(to endpoint: NWEndpoint, parameters: NWParameters = FerryTransport.parameters()) {
        self.init(connection: NWConnection(to: endpoint, using: parameters))
    }

    /// A connection accepted by a listener that used ``FerryTransport/parameters(base:)``.
    public convenience init(accepted connection: NWConnection) {
        self.init(connection: connection)
    }

    private init(connection: NWConnection) {
        self.connection = connection
        self.queue = DispatchQueue(label: "com.caleb.markdownferry.connection")
        var continuation: AsyncThrowingStream<FerryMessage, any Error>.Continuation!
        let stream = AsyncThrowingStream<FerryMessage, any Error> { continuation = $0 }
        self.continuation = continuation
        self.incoming = FerryIncomingMessages(stream: stream)
        continuation.onTermination = { [connection] _ in
            connection.cancel()
        }
    }

    /// Starts the underlying connection and the receive loop. Safe to call more than once.
    public func start() {
        let begin = lifetime.withLock { lifetime -> Bool in
            guard lifetime == .idle else { return false }
            lifetime = .running
            return true
        }
        guard begin else { return }

        let continuation = self.continuation
        connection.stateUpdateHandler = { state in
            switch state {
            case .failed(let error):
                continuation.finish(throwing: FerryProtocolError.transport(error))
            case .cancelled:
                continuation.finish()
            case .setup, .waiting, .preparing, .ready:
                break
            @unknown default:
                break
            }
        }
        Self.receive(on: connection, continuation: continuation)
        connection.start(queue: queue)

        let stop = lifetime.withLock { $0 == .stopped }
        if stop {
            connection.cancel()
        }
    }

    public func send(_ message: FerryMessage) async throws(FerryProtocolError) {
        start()
        let payload = try FerryMessageCodec.encode(message)
        let metadata = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
        let context = NWConnection.ContentContext(identifier: "ferry.message", metadata: [metadata])
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, FerryProtocolError>) in
            connection.send(
                content: payload,
                contentContext: context,
                isComplete: true,
                completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: .transport(error))
                    } else {
                        continuation.resume()
                    }
                }
            )
        }
    }

    /// Incoming messages. Reading this starts the connection.
    public var messages: FerryIncomingMessages {
        start()
        return incoming
    }

    public func cancel() {
        lifetime.withLock { $0 = .stopped }
        continuation.finish()
        connection.cancel()
    }

    deinit {
        cancel()
    }

    private static func receive(
        on connection: NWConnection,
        continuation: AsyncThrowingStream<FerryMessage, any Error>.Continuation
    ) {
        connection.receiveMessage { content, _, _, error in
            if let error {
                continuation.finish(throwing: FerryProtocolError.transport(error))
                return
            }
            guard let content else {
                continuation.finish()
                return
            }
            do {
                let message = try FerryMessageCodec.decode(content)
                _ = continuation.yield(message)
            } catch let failure as FerryProtocolError {
                continuation.finish(throwing: failure)
                return
            } catch {
                continuation.finish(throwing: FerryProtocolError.malformedMessage)
                return
            }
            receive(on: connection, continuation: continuation)
        }
    }

    private enum Lifetime {
        case idle
        case running
        case stopped
    }
}

/// Async sequence of messages read from a ``FerryConnection``.
public struct FerryIncomingMessages: AsyncSequence, Sendable {
    public typealias Element = FerryMessage
    public typealias Failure = FerryProtocolError

    fileprivate let stream: AsyncThrowingStream<FerryMessage, any Error>

    fileprivate init(stream: AsyncThrowingStream<FerryMessage, any Error>) {
        self.stream = stream
    }

    public func makeAsyncIterator() -> Iterator {
        Iterator(base: stream.makeAsyncIterator())
    }

    public struct Iterator: AsyncIteratorProtocol {
        fileprivate var base: AsyncThrowingStream<FerryMessage, any Error>.Iterator

        public mutating func next() async throws(FerryProtocolError) -> FerryMessage? {
            do {
                return try await base.next()
            } catch let error as FerryProtocolError {
                throw error
            } catch is CancellationError {
                throw .connectionClosed
            } catch {
                throw .connectionFailed
            }
        }
    }
}
