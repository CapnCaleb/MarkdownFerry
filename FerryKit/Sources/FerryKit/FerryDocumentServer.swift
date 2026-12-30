import Foundation
import Network
import Synchronization

/// What became of a review that arrived.
public enum ReviewReceipt: Equatable, Sendable {
    /// It is on disk.
    case saved
    /// It could not be written.
    case notSaved
    /// There is no folder to write it in. It was not kept anywhere.
    case noFolder

    fileprivate func reply(to id: ReviewID) -> FerryMessage {
        switch self {
        case .saved: .reviewReceived(id: id)
        case .notSaved: .error(.reviewNotSaved)
        case .noFolder: .error(.noReviewsFolder)
        }
    }
}

/// Speaks the document protocol on connections that have already been admitted.
///
/// Pairing owns the handshake. This type owns everything after it: hello, list, fetch, a review
/// coming back, and the added, changed, and removed notices. The connection stays open so a later edit can
/// be pushed. One peer has one connection; a new one replaces the old.
@MainActor
public final class FerryDocumentServer {
    private let registry: VendedDocumentRegistry
    private var sessions: [FerryDeviceID: PeerSession] = [:]
    /// The event task is stored here so `deinit` can cancel it. The task itself is created
    /// after every property exists: a `Task` that captures `self` cannot initialize one of them.
    nonisolated private let events: EventTask
    nonisolated private let opened = Mutex<[ObjectIdentifier: FerryConnection]>([:])

    /// Called when a peer's hello is accepted and the name is not blank.
    ///
    /// The name is already fitted. The Mac shows it for that trusted device.
    public var onHello: (@MainActor (FerryDeviceID, String) -> Void)?

    /// Keeps a review from a peer that has said hello. The peer is told what this returns.
    ///
    /// With no handler every review is refused.
    public var onReview: (@MainActor (FerryDeviceID, Review) async -> ReviewReceipt)?

    public init(registry: VendedDocumentRegistry) {
        self.registry = registry
        let events = EventTask()
        self.events = events
        let stream = registry.events
        events.store(Task { [weak self] in
            for await event in stream {
                if Task.isCancelled { return }
                guard let message = self?.message(for: event) else { return }
                let pipes = self?.greetedPipes() ?? []
                for pipe in pipes {
                    if Task.isCancelled { return }
                    _ = await pipe.reply(message)
                }
            }
        })
    }

    deinit {
        events.cancel()
        let connections = opened.withLock { open -> [FerryConnection] in
            let values = Array(open.values)
            open.removeAll()
            return values
        }
        for connection in connections {
            connection.cancel()
        }
    }

    /// Starts document traffic on `connection`. The connection is already up. No pairing bytes are read here.
    public func serve(_ connection: NWConnection, peer: FerryDeviceID) {
        sessions[peer]?.cancel()
        let ferry = FerryConnection(accepted: connection)
        let pipe = PeerPipe(ferry)
        let session = PeerSession(connection: ferry, pipe: pipe)
        sessions[peer] = session
        opened.withLock { $0[ObjectIdentifier(ferry)] = ferry }
        session.task = Task { [weak self] in
            let peer = peer
            let connection = ferry
            let pipe = pipe
            defer { self?.endSession(peer: peer, connection: connection) }
            var incoming = connection.messages.makeAsyncIterator()
            do {
                while let message = try await incoming.next() {
                    if Task.isCancelled { break }
                    // `plan` returns before the reply is sent, so the receive wait does not keep the server alive.
                    guard let plan = self?.plan(message, peer: peer) else { break }
                    switch plan {
                    case .stay:
                        continue
                    case .keep(let review):
                        // The handler is copied out, so a slow disk does not keep the server alive.
                        let keep = self?.onReview
                        let receipt = await keep?(peer, review) ?? .notSaved
                        guard await pipe.reply(receipt.reply(to: review.id)) else {
                            connection.cancel()
                            return
                        }
                    case .send(let reply, let thenClose):
                        let sent = await pipe.reply(reply)
                        if !sent || thenClose {
                            connection.cancel()
                            return
                        }
                    }
                }
            } catch {
                return
            }
        }
    }

    /// Closes the live connection for `peer`. The listener is the caller's to restart.
    public func disconnect(_ peer: FerryDeviceID) {
        sessions.removeValue(forKey: peer)?.cancel()
    }

    public func disconnectAll() {
        let live = Array(sessions.values)
        sessions.removeAll()
        for session in live {
            session.cancel()
        }
    }

    private func endSession(peer: FerryDeviceID, connection: FerryConnection) {
        if sessions[peer]?.connection === connection {
            sessions[peer] = nil
        }
        opened.withLock { open in
            _ = open.removeValue(forKey: ObjectIdentifier(connection))
        }
    }

    /// What to send for one request. The network write happens after this returns.
    private func plan(_ message: FerryMessage, peer: FerryDeviceID) -> SessionPlan {
        switch message {
        case .hello(let version, let deviceName):
            do {
                try FerryProtocol.accept(version: version)
                sessions[peer]?.greeted = true
                let name = FerryDeviceName.fitting(deviceName)
                if !name.isEmpty {
                    onHello?(peer, name)
                }
                return .stay
            } catch {
                return .send(.error(.unsupportedVersion), thenClose: true)
            }
        case .listDocuments:
            guard sessions[peer]?.greeted == true else {
                return .send(.error(.malformedMessage), thenClose: false)
            }
            return .send(.documentList(registry.listings()), thenClose: false)
        case .fetchDocument(let id):
            guard sessions[peer]?.greeted == true else {
                return .send(.error(.malformedMessage), thenClose: false)
            }
            do {
                let body = try registry.body(for: id)
                return .send(.document(body), thenClose: false)
            } catch {
                return .send(.error(.notFound), thenClose: false)
            }
        case .review(let review):
            guard sessions[peer]?.greeted == true, !review.items.isEmpty else {
                return .send(.error(.malformedMessage), thenClose: false)
            }
            return .keep(review)
        case .document, .documentList, .documentChanged, .documentRemoved, .documentAdded, .reviewReceived, .error:
            return .send(.error(.malformedMessage), thenClose: false)
        }
    }

    private func message(for event: VendedDocumentEvent) -> FerryMessage {
        switch event {
        case .added(let listing):
            .documentAdded(listing)
        case .changed(let listing):
            .documentChanged(listing)
        case .removed(let id):
            .documentRemoved(id: id)
        }
    }

    private func greetedPipes() -> [PeerPipe] {
        sessions.values.filter(\.greeted).map(\.pipe)
    }
}

private enum SessionPlan {
    case stay
    case keep(Review)
    case send(FerryMessage, thenClose: Bool)
}

@MainActor
private final class PeerSession {
    let connection: FerryConnection
    let pipe: PeerPipe
    var greeted = false
    var task: Task<Void, Never>?

    init(connection: FerryConnection, pipe: PeerPipe) {
        self.connection = connection
        self.pipe = pipe
    }

    func cancel() {
        task?.cancel()
        connection.cancel()
    }
}

/// Cancel handle for the registry event loop. `deinit` runs off the main actor.
private final class EventTask: Sendable {
    private let task = Mutex<Task<Void, Never>?>(nil)

    func store(_ task: Task<Void, Never>) {
        self.task.withLock { $0 = task }
    }

    func cancel() {
        let running = task.withLock { stored -> Task<Void, Never>? in
            let running = stored
            stored = nil
            return running
        }
        running?.cancel()
    }
}

/// One connection's sends, in order. The receive loop and the change notices share it.
private actor PeerPipe {
    private let connection: FerryConnection

    init(_ connection: FerryConnection) {
        self.connection = connection
    }

    /// Sends `message`. A document that does not fit becomes ``FerryMessage/error(_:)`` `.frameTooLarge`.
    /// Returns false when the connection is no longer usable.
    func reply(_ message: FerryMessage) async -> Bool {
        do {
            try await connection.send(message)
            return true
        } catch FerryProtocolError.frameTooLarge {
            do {
                try await connection.send(.error(.frameTooLarge))
                return true
            } catch {
                return false
            }
        } catch {
            return false
        }
    }
}
