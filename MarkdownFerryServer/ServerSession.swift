import Foundation
import Network
import Observation
import FerryKit

/// Runs this Mac as a server: pairing, discovery, and the document session on each connection.
///
/// An admitted connection stays open. The document server reads hello, list, fetch, and a
/// finished review on it, and pushes changed and removed notices later. The listener restarts after a pair or an
/// unpair so the new key set is copied in. Restarting the listener does not close connections
/// that are already open; unpair closes that one peer itself.
@MainActor
@Observable
final class ServerSession {
    let documents: ServerDocuments
    let folders: ServerFolders
    let devices: ServerDevices
    let reviews: ServerReviews

    @ObservationIgnored private let documentServer: FerryDocumentServer
    @ObservationIgnored private var advertiser: FerryAdvertiser?
    @ObservationIgnored private let pairing: FerryPairing?
    /// In-flight handshakes. `deinit` cancels them; the handshake task does not keep the session alive.
    nonisolated private let handshakes = HandshakeBox()

    /// `advertise` is false for a session that should not publish Bonjour, including previews.
    init(
        advertise: Bool = true,
        keys: any PairingKeyStore = KeychainPairingKeyStore(),
        savedFolders: WatchedFolderStore = WatchedFolderStore(),
        savedReviewsFolder: ReviewsFolderStore = ReviewsFolderStore()
    ) {
        let registry = VendedDocumentRegistry()
        reviews = ServerReviews(folder: ServerReviewsFolder(store: savedReviewsFolder))
        documents = ServerDocuments(registry: registry)
        folders = ServerFolders(registry: registry, store: savedFolders)
        documentServer = FerryDocumentServer(registry: registry)

        let stored: FerryPairing?
        do {
            stored = try FerryPairing(store: keys)
        } catch {
            stored = nil
        }
        pairing = stored
        advertiser = nil

        if let stored {
            let devices = ServerDevices(pairing: stored)
            self.devices = devices
            devices.onUnpair = { [weak self] peer in
                self?.didUnpair(peer)
            }
            documentServer.onHello = { [weak self] peer, name in
                self?.devices.remember(name, for: peer)
            }
            documentServer.onReview = { [weak self] peer, review in
                guard let self else { return .notSaved }
                return await reviews.receive(review, from: devices.label(for: peer))
            }
            reviews.onArrival = ReviewArrivalNotice.post
            reviews.onRefusal = ReviewArrivalNotice.postNoFolder
            if advertise {
                publish(pairing: stored, devices: devices)
            }
        } else {
            devices = .unavailable()
        }
    }

    /// A window preview. No keychain, and nothing is published.
    static var preview: ServerSession {
        let registry = VendedDocumentRegistry()
        return ServerSession(
            documents: ServerDocuments(registry: registry),
            folders: ServerFolders(registry: registry, store: nil),
            devices: .unavailable(),
            reviews: ServerReviews(folder: ServerReviewsFolder(store: nil)),
            documentServer: FerryDocumentServer(registry: registry),
            pairing: nil
        )
    }

    private init(
        documents: ServerDocuments,
        folders: ServerFolders,
        devices: ServerDevices,
        reviews: ServerReviews,
        documentServer: FerryDocumentServer,
        pairing: FerryPairing?
    ) {
        self.documents = documents
        self.folders = folders
        self.devices = devices
        self.reviews = reviews
        self.documentServer = documentServer
        self.pairing = pairing
        advertiser = nil
    }

    deinit {
        handshakes.cancelAll()
    }

    private func publish(pairing: FerryPairing, devices: ServerDevices) {
        let name = FerryService.fitting(Host.current().localizedName ?? "")
        let advertiser = FerryAdvertiser(deviceID: pairing.localDeviceID, serviceName: name)
        self.advertiser = advertiser
        advertiser.makeParameters = { [pairing, devices] in
            guard let passcode = devices.passcode else { return nil }
            return try? pairing.listenerParameters(passcode: passcode)
        }
        advertiser.onConnection = { [weak self] connection in
            self?.accept(connection)
        }
        advertiser.start()
    }

    private func accept(_ connection: NWConnection) {
        let pairing = pairing
        let token = handshakes.add(connection)
        Task { [weak self] in
            defer { self?.handshakes.remove(token) }
            guard let pairing else {
                connection.cancel()
                return
            }
            do {
                let admission = try await pairing.receive(connection)
                guard let self else {
                    connection.cancel()
                    return
                }
                self.handshakes.remove(token)
                self.admit(admission, on: connection)
            } catch {
                connection.cancel()
            }
        }
    }

    private func admit(_ admission: FerryAdmission, on connection: NWConnection) {
        switch admission {
        case .paired(let peer):
            devices.notePaired()
            advertiser?.restart()
            documentServer.serve(connection, peer: peer)
        case .trusted(let peer):
            documentServer.serve(connection, peer: peer)
        }
    }

    private func didUnpair(_ peer: FerryDeviceID) {
        documentServer.disconnect(peer)
        advertiser?.restart()
    }
}

/// Connections still in the pairing handshake. Cancelled when the session is released.
nonisolated private final class HandshakeBox: @unchecked Sendable {
    private let lock = NSLock()
    private var connections: [UUID: NWConnection] = [:]

    func add(_ connection: NWConnection) -> UUID {
        let id = UUID()
        lock.lock()
        connections[id] = connection
        lock.unlock()
        return id
    }

    func remove(_ id: UUID) {
        lock.lock()
        connections[id] = nil
        lock.unlock()
    }

    func cancelAll() {
        lock.lock()
        let open = Array(connections.values)
        connections.removeAll()
        lock.unlock()
        for connection in open {
            connection.cancel()
        }
    }
}
