import Foundation
import Network
import Observation
import FerryKit

/// Runs this Mac as a server: pairing, discovery, and the document session on each connection.
///
/// An admitted connection stays open. The document server reads hello, list, and fetch on it,
/// and pushes changed and removed notices later. The listener restarts after a pair or an
/// unpair so the new key set is copied in. Restarting the listener does not close connections
/// that are already open; unpair closes that one peer itself.
@MainActor
@Observable
final class ServerSession {
    let documents: ServerDocuments
    let devices: ServerDevices

    @ObservationIgnored private let documentServer: FerryDocumentServer
    @ObservationIgnored private var advertiser: FerryAdvertiser?
    @ObservationIgnored private let pairing: FerryPairing?

    /// `advertise` is false for a session that should not publish Bonjour, including previews.
    init(advertise: Bool = true) {
        let registry = VendedDocumentRegistry()
        documents = ServerDocuments(registry: registry)
        documentServer = FerryDocumentServer(registry: registry)

        let stored: FerryPairing?
        do {
            stored = try FerryPairing(store: KeychainPairingKeyStore())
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
            devices: .unavailable(),
            documentServer: FerryDocumentServer(registry: registry),
            pairing: nil
        )
    }

    private init(
        documents: ServerDocuments,
        devices: ServerDevices,
        documentServer: FerryDocumentServer,
        pairing: FerryPairing?
    ) {
        self.documents = documents
        self.devices = devices
        self.documentServer = documentServer
        self.pairing = pairing
        advertiser = nil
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
        Task {
            await finish(connection)
        }
    }

    private func finish(_ connection: NWConnection) async {
        guard let pairing else {
            connection.cancel()
            return
        }
        do {
            switch try await pairing.receive(connection) {
            case .paired(let peer):
                devices.notePaired()
                advertiser?.restart()
                documentServer.serve(connection, peer: peer)
            case .trusted(let peer):
                documentServer.serve(connection, peer: peer)
            }
        } catch {
            connection.cancel()
        }
    }

    private func didUnpair(_ peer: FerryDeviceID) {
        documentServer.disconnect(peer)
        advertiser?.restart()
    }
}
