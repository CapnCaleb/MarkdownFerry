import Foundation
import Network
import Synchronization

/// Speaks the document protocol on connections that have already been admitted.
///
/// Pairing owns the handshake. This type owns everything after it: hello, list, fetch,
/// and the added, changed, and removed notices. The connection stays open so a later edit can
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

    public init(registry: VendedDocumentRegistry) {
        self.registry = registry
        let events = EventTask()
        self.events = events
        let stream = registry.events
        events.store(Task { [weak self] in
            for await event in stream {
                if Task.isCancelled { return }
                await self?.broadcast(event)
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
            await self?.run(peer: peer, connection: ferry, pipe: pipe)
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

    private func run(peer: FerryDeviceID, connection: FerryConnection, pipe: PeerPipe) async {
        defer {
            if sessions[peer]?.connection === connection {
                sessions[peer] = nil
            }
            opened.withLock { open in
                _ = open.removeValue(forKey: ObjectIdentifier(connection))
            }
        }
        var incoming = connection.messages.makeAsyncIterator()
        do {
            while let message = try await incoming.next() {
                if Task.isCancelled { break }
                let continueSession = await handle(message, peer: peer, pipe: pipe)
                if !continueSession {
                    connection.cancel()
                    break
                }
            }
        } catch {
            return
        }
    }

    /// `false` means the session should close.
    private func handle(_ message: FerryMessage, peer: FerryDeviceID, pipe: PeerPipe) async -> Bool {
        switch message {
        case .hello(let version, let deviceName):
            do {
                try FerryProtocol.accept(version: version)
                sessions[peer]?.greeted = true
                let name = FerryDeviceName.fitting(deviceName)
                if !name.isEmpty {
                    onHello?(peer, name)
                }
                return true
            } catch {
                _ = await pipe.reply(.error(.unsupportedVersion))
                return false
            }
        case .listDocuments:
            guard sessions[peer]?.greeted == true else {
                return await pipe.reply(.error(.malformedMessage))
            }
            return await pipe.reply(.documentList(registry.listings()))
        case .fetchDocument(let id):
            guard sessions[peer]?.greeted == true else {
                return await pipe.reply(.error(.malformedMessage))
            }
            do {
                let body = try registry.body(for: id)
                return await pipe.reply(.document(body))
            } catch {
                return await pipe.reply(.error(.notFound))
            }
        case .document, .documentList, .documentChanged, .documentRemoved, .documentAdded, .error:
            return await pipe.reply(.error(.malformedMessage))
        }
    }

    private func broadcast(_ event: VendedDocumentEvent) async {
        let message: FerryMessage
        switch event {
        case .added(let listing):
            message = .documentAdded(listing)
        case .changed(let id, let contentHash):
            message = .documentChanged(id: id, contentHash: contentHash)
        case .removed(let id):
            message = .documentRemoved(id: id)
        }
        for session in sessions.values where session.greeted {
            _ = await session.pipe.reply(message)
        }
    }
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
