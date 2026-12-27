import Foundation
import Observation
import FerryKit

/// The passcode a new device types, and the devices that already have a key.
///
/// The passcode changes after a device pairs. Names are not part of the handshake, so a
/// trusted row shows that device's id.
@MainActor
@Observable
final class ServerDevices {
    private(set) var passcode: PairingPasscode?
    private(set) var trusted: [FerryDeviceID] = []
    private(set) var status: String?

    @ObservationIgnored private let pairing: FerryPairing?
    /// The session disconnects that peer and restarts the listener. Empty until the session is ready.
    @ObservationIgnored var onUnpair: (FerryDeviceID) -> Void = { _ in }

    init(pairing: FerryPairing) {
        self.pairing = pairing
        passcode = PairingPasscode.generate()
        reload()
    }

    /// The key store could not be opened. Vending files on this Mac still works.
    static func unavailable() -> ServerDevices {
        ServerDevices(pairing: nil, passcode: nil, status: "Pairing is unavailable.")
    }

    private init(pairing: FerryPairing?, passcode: PairingPasscode?, status: String?) {
        self.pairing = pairing
        self.passcode = passcode
        self.status = status
    }

    /// A passcode exchange just finished. The next device needs a new code.
    func notePaired() {
        passcode = PairingPasscode.generate()
        reload()
        status = nil
    }

    func unpair(_ peer: FerryDeviceID) {
        guard let pairing else { return }
        do {
            try pairing.unpair(peer)
        } catch {
            status = "Could not unpair that device."
            return
        }
        reload()
        onUnpair(peer)
    }

    private func reload() {
        guard let pairing else {
            trusted = []
            return
        }
        do {
            trusted = try pairing.trustedDeviceIDs().sorted {
                $0.rawValue.uuidString < $1.rawValue.uuidString
            }
        } catch {
            trusted = []
            status = "Trusted devices could not be read."
        }
    }
}
