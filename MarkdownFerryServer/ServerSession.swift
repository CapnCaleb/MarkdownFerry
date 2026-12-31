import AppKit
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
    /// Ends when the session is released.
    @ObservationIgnored private var quitting: NotificationCenter.ObservationToken?
    @ObservationIgnored private var waking: NotificationCenter.ObservationToken?
    @ObservationIgnored private let installID: UUID
    /// In-flight handshakes. `deinit` cancels them; the handshake task does not keep the session alive.
    nonisolated private let handshakes = HandshakeBox()

    /// `advertise` is false for a session that should not publish Bonjour, including previews.
    init(
        advertise: Bool = true,
        keys: any PairingKeyStore = KeychainPairingKeyStore(),
        installID: UUID = InstallIDStore().id,
        savedFolders: WatchedFolderStore = WatchedFolderStore(),
        savedReviewsFolder: ReviewsFolderStore = ReviewsFolderStore()
    ) {
        self.installID = installID
        let registry = VendedDocumentRegistry()
        reviews = ServerReviews(folder: ServerReviewsFolder(store: savedReviewsFolder))
        documents = ServerDocuments(registry: registry)
        folders = ServerFolders(registry: registry, store: savedFolders)
        documentServer = FerryDocumentServer(registry: registry)

        let devices = ServerDevices(keys: keys)
        self.devices = devices
        devices.onOpen = { [weak self] pairing in
            guard advertise else { return }
            self?.publish(pairing)
        }
        devices.onFailure = { [weak self] in
            self?.advertiser = nil
        }
        devices.onReset = { [weak self] in
            self?.disconnectEveryone()
        }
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
        quitting = NotificationCenter.default.addObserver(of: NSApplication.self, for: .willTerminate) { [weak self] _ in
            self?.shutDown()
        }
        // Devices saw no change when this Mac went to sleep. Advertising again is what tells them it is back.
        waking = NSWorkspace.shared.notificationCenter.addObserver(of: NSWorkspace.self, for: .didWake) { [weak self] _ in
            self?.advertiser?.restart()
        }
        // The Keychain can wait for an answer from the person, and this task does not keep the session alive.
        Task { await devices.open() }
    }

    /// A window preview. The keychain is never read, and nothing is published.
    static var preview: ServerSession {
        let registry = VendedDocumentRegistry()
        return ServerSession(
            documents: ServerDocuments(registry: registry),
            folders: ServerFolders(registry: registry, store: nil),
            devices: ServerDevices(keys: KeychainPairingKeyStore()),
            reviews: ServerReviews(folder: ServerReviewsFolder(store: nil)),
            documentServer: FerryDocumentServer(registry: registry)
        )
    }

    private init(
        documents: ServerDocuments,
        folders: ServerFolders,
        devices: ServerDevices,
        reviews: ServerReviews,
        documentServer: FerryDocumentServer
    ) {
        installID = UUID()
        self.documents = documents
        self.folders = folders
        self.devices = devices
        self.reviews = reviews
        self.documentServer = documentServer
    }

    deinit {
        handshakes.cancelAll()
    }

    /// Withdraws the Mac from the network, closes every connection, and lets go of every file and folder.
    ///
    /// Runs however the app quits: the button, Command-Q, logging out, or shutting down.
    func shutDown() {
        devices.onOpen = { _ in }
        disconnectEveryone()
        documents.close()
        folders.close()
        reviews.close()
    }

    private func disconnectEveryone() {
        advertiser = nil
        handshakes.cancelAll()
        documentServer.disconnectAll()
    }

    private func publish(_ pairing: FerryPairing) {
        let name = FerryService.fitting(Host.current().localizedName ?? "")
        let advertiser = FerryAdvertiser(
            deviceID: pairing.localDeviceID,
            serviceName: name,
            installID: installID
        )
        self.advertiser = advertiser
        advertiser.makeParameters = { [devices] in
            devices.listenerParameters()
        }
        advertiser.onConnection = { [weak self] connection in
            self?.accept(connection)
        }
        advertiser.start()
    }

    private func accept(_ connection: NWConnection) {
        let pairing = devices.pairing
        let token = handshakes.add(connection)
        Task { [weak self] in
            defer { self?.handshakes.remove(token) }
            guard let pairing else {
                connection.cancel()
                return
            }
            do throws(PairingError) {
                let admission = try await pairing.receive(connection)
                guard let self else {
                    connection.cancel()
                    return
                }
                self.handshakes.remove(token)
                self.admit(admission, on: connection)
            } catch {
                connection.cancel()
                self?.devices.noteHandshakeFailure(error)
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
