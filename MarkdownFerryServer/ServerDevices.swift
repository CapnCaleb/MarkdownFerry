import Foundation
import Network
import Observation
import FerryKit

/// One paired device. `name` is empty until that device says hello.
nonisolated struct TrustedDevice: Identifiable, Equatable {
    let id: FerryDeviceID
    var name: String

    var showsName: Bool { !name.isEmpty }

    var label: String {
        showsName ? name : id.rawValue.uuidString
    }
}

/// Whether the pairing keys have been read from the Keychain. Nothing can pair or connect until they have.
enum PairingAccess: Equatable {
    /// The Keychain has been asked. macOS may be asking the person, so this can last.
    case opening
    case open
    /// Someone was asked to allow it, and refused or dismissed the question.
    case denied
    case unreadable
}

/// The passcode a new device types, and the devices that already have a key.
///
/// The passcode changes after a device pairs. A row uses the name from hello when the device
/// has sent one, and the device id until then.
///
/// The keys are read away from the main actor, because the Keychain waits for the person to answer. When they
/// cannot be read there is no passcode, and ``open()`` tries again. Keys are never kept only in memory instead.
@MainActor
@Observable
final class ServerDevices {
    private(set) var access = PairingAccess.opening
    private(set) var passcode: PairingPasscode?
    private(set) var trusted: [TrustedDevice] = []
    private(set) var status: String?

    /// Nil until the keys are read, and after they cannot be.
    @ObservationIgnored private(set) var pairing: FerryPairing?
    @ObservationIgnored private let keys: any PairingKeyStore
    @ObservationIgnored private var isWorking = false
    @ObservationIgnored private var remembered: [FerryDeviceID: String] = [:]
    /// Made while the keys were read, for the first listener. Reading them again could ask the person again.
    @ObservationIgnored private var firstParameters: NWParameters?

    /// The keys were read. The session starts listening.
    @ObservationIgnored var onOpen: (FerryPairing) -> Void = { _ in }
    /// The keys can no longer be read. The session stops listening.
    @ObservationIgnored var onFailure: () -> Void = {}
    /// Every key is about to be deleted. The session disconnects every device.
    @ObservationIgnored var onReset: () -> Void = {}
    /// The session disconnects that peer and restarts the listener. Empty until the session is ready.
    @ObservationIgnored var onUnpair: (FerryDeviceID) -> Void = { _ in }

    /// Reads nothing. Call ``open()``.
    init(keys: any PairingKeyStore) {
        self.keys = keys
    }

    /// Reads the keys, at launch and for Try Again. Does nothing when they are already open or being read.
    func open() async {
        guard !isWorking, access != .open else { return }
        isWorking = true
        defer { isWorking = false }
        access = .opening
        await load()
    }

    /// Deletes this Mac's pairing keys and makes new ones. Every device has to pair again.
    func reset() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        close(.opening)
        remembered = [:]
        onReset()
        do {
            try await Self.erase(keys)
        } catch {
            close(Self.access(after: error))
            return
        }
        await load()
    }

    /// The keys a new listener accepts. Nil when they cannot be read, which the window then says.
    func listenerParameters() -> NWParameters? {
        if let first = firstParameters {
            firstParameters = nil
            return first
        }
        guard let pairing, let passcode else { return nil }
        do {
            return try pairing.listenerParameters(passcode: passcode)
        } catch {
            fail(error)
            return nil
        }
    }

    /// A handshake ended early. Only the Keychain refusing is this Mac's problem to show.
    func noteHandshakeFailure(_ error: PairingError) {
        switch error {
        case .storeDenied, .storeFailed:
            fail(error)
        case .invalidPasscode, .notPaired, .handshakeFailed, .keyRejected, .unreachable:
            break
        }
    }

    /// A passcode exchange just finished. The next device needs a new code.
    func notePaired() {
        guard pairing != nil else { return }
        passcode = PairingPasscode.generate()
        firstParameters = nil
        status = nil
        reload()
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
        firstParameters = nil
        reload()
        onUnpair(peer)
    }

    /// Hello named this device. The list uses the name the next time it reloads, including after relaunch.
    func remember(_ name: String, for peer: FerryDeviceID) {
        let fitted = FerryDeviceName.fitting(name)
        guard !fitted.isEmpty else { return }
        remembered[peer] = fitted
        // Saving a name that is already saved could make macOS ask about it again.
        guard !trusted.contains(TrustedDevice(id: peer, name: fitted)) else { return }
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

    private func load() async {
        do {
            let opened = try await Self.read(keys, remembered: remembered)
            pairing = opened.pairing
            passcode = opened.passcode
            trusted = opened.trusted
            firstParameters = opened.parameters
            status = nil
            access = .open
            onOpen(opened.pairing)
        } catch {
            close(Self.access(after: error))
        }
    }

    private func reload() {
        guard let pairing else { return }
        do {
            trusted = try Self.trustedDevices(pairing, remembered: remembered)
        } catch {
            fail(error)
        }
    }

    /// Keys that were readable no longer are.
    private func fail(_ error: PairingError) {
        close(Self.access(after: error))
        onFailure()
    }

    private func close(_ access: PairingAccess) {
        pairing = nil
        passcode = nil
        trusted = []
        firstParameters = nil
        status = nil
        self.access = access
    }

    private static func access(after error: PairingError) -> PairingAccess {
        error == .storeDenied ? .denied : .unreadable
    }

    /// Reads every item once, so any question macOS has is asked now and not when a device connects.
    @concurrent
    private static func read(
        _ keys: any PairingKeyStore,
        remembered: [FerryDeviceID: String]
    ) async throws(PairingError) -> OpenedPairing {
        let pairing = try FerryPairing(store: keys)
        let passcode = PairingPasscode.generate()
        return OpenedPairing(
            pairing: pairing,
            passcode: passcode,
            trusted: try trustedDevices(pairing, remembered: remembered),
            parameters: try pairing.listenerParameters(passcode: passcode)
        )
    }

    @concurrent
    private static func erase(_ keys: any PairingKeyStore) async throws(PairingError) {
        try FerryPairing.reset(keys)
    }

    nonisolated private static func trustedDevices(
        _ pairing: FerryPairing,
        remembered: [FerryDeviceID: String]
    ) throws(PairingError) -> [TrustedDevice] {
        var devices: [TrustedDevice] = []
        for id in try pairing.trustedDeviceIDs() {
            let stored = try pairing.deviceName(for: id)
            devices.append(TrustedDevice(id: id, name: remembered[id] ?? stored ?? ""))
        }
        return devices.sorted { lhs, rhs in
            if lhs.label == rhs.label {
                return lhs.id.rawValue.uuidString < rhs.id.rawValue.uuidString
            }
            return lhs.label < rhs.label
        }
    }
}

/// Everything read from the Keychain in one go.
nonisolated private struct OpenedPairing: Sendable {
    let pairing: FerryPairing
    let passcode: PairingPasscode
    let trusted: [TrustedDevice]
    let parameters: NWParameters
}
