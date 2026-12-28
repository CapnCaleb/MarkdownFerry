import Foundation
import Observation
import FerryKit

/// One paired device. `name` is empty until that device says hello.
struct TrustedDevice: Identifiable, Equatable {
    let id: FerryDeviceID
    var name: String

    var showsName: Bool { !name.isEmpty }

    var label: String {
        showsName ? name : id.rawValue.uuidString
    }
}

/// The passcode a new device types, and the devices that already have a key.
///
/// The passcode changes after a device pairs. A row uses the name from hello when the device
/// has sent one, and the device id until then.
@MainActor
@Observable
final class ServerDevices {
    private(set) var passcode: PairingPasscode?
    private(set) var trusted: [TrustedDevice] = []
    private(set) var status: String?

    @ObservationIgnored private let pairing: FerryPairing?
    @ObservationIgnored private var remembered: [FerryDeviceID: String] = [:]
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
        remembered[peer] = nil
        do {
            try pairing.unpair(peer)
        } catch {
            status = "Could not unpair that device."
            return
        }
        reload()
        onUnpair(peer)
    }

    /// Hello named this device. The list uses the name the next time it reloads, including after relaunch.
    func remember(_ name: String, for peer: FerryDeviceID) {
        let fitted = FerryDeviceName.fitting(name)
        guard !fitted.isEmpty else { return }
        remembered[peer] = fitted
        if let pairing {
            do {
                try pairing.rememberDeviceName(fitted, for: peer)
            } catch {
                status = "The device name could not be saved."
            }
        }
        reload()
    }

    /// What to call a device in a list of what it sent.
    func label(for peer: FerryDeviceID) -> String {
        guard let device = trusted.first(where: { $0.id == peer }), device.showsName else { return "a paired device" }
        return device.name
    }

    private func reload() {
        guard let pairing else {
            trusted = []
            return
        }
        do {
            trusted = try pairing.trustedDeviceIDs().map { id in
                let stored = try pairing.deviceName(for: id)
                let name = remembered[id] ?? stored ?? ""
                return TrustedDevice(id: id, name: name)
            }
            .sorted { lhs, rhs in
                if lhs.label == rhs.label {
                    return lhs.id.rawValue.uuidString < rhs.id.rawValue.uuidString
                }
                return lhs.label < rhs.label
            }
        } catch {
            trusted = []
            status = "Trusted devices could not be read."
        }
    }
}
