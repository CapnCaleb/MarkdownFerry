import FerryKit
import Foundation
import Network
import Observation

/// Menu bar server's pairing and discovery. Shows one passcode and advertises this Mac.
///
/// A finished passcode exchange is closed. Document sessions are a later step. The passcode
/// changes after a peer pairs, and the advertiser restarts so the new key is in the listener.
@MainActor
@Observable
final class ServerSession {
    private(set) var passcode: PairingPasscode?
    private let pairing: FerryPairing?
    private let passcodes: PasscodeSource?
    private var advertiser: FerryAdvertiser?

    init() {
        do {
            let pairing = try FerryPairing(store: KeychainPairingKeyStore())
            let passcodes = PasscodeSource(PairingPasscode.generate())
            self.pairing = pairing
            self.passcodes = passcodes
            self.passcode = passcodes.passcode
            let advertiser = FerryAdvertiser(
                deviceID: pairing.localDeviceID,
                serviceName: FerryService.fitting(Host.current().localizedName ?? "")
            )
            self.advertiser = advertiser
            // The passcode lives in `passcodes` so the listener can read it without capturing
            // this session. A weak capture would be nil while `init` is still running.
            advertiser.makeParameters = { [pairing, passcodes] in
                try? pairing.listenerParameters(passcode: passcodes.passcode)
            }
            advertiser.onConnection = { [weak self] connection in
                self?.accept(connection)
            }
            advertiser.start()
        } catch {
            pairing = nil
            passcodes = nil
            passcode = nil
            advertiser = nil
        }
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
            let admission = try await pairing.receive(connection)
            connection.cancel()
            if case .paired = admission {
                let next = PairingPasscode.generate()
                passcodes?.passcode = next
                passcode = next
                advertiser?.restart()
            }
        } catch {
            connection.cancel()
        }
    }
}

/// Current passcode, shared with the advertiser's parameter closure.
@MainActor
private final class PasscodeSource {
    var passcode: PairingPasscode

    init(_ passcode: PairingPasscode) {
        self.passcode = passcode
    }
}
