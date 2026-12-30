import Foundation
import Security
import Testing
@testable import FerryKit

@Test func onlyARefusalByAPersonCountsAsDenied() {
    for status in [errSecUserCanceled, errSecAuthFailed, errSecNoAccessForItem] {
        #expect(PairingKeyStoreError.failed(status).isDenied)
        #expect(PairingError(.failed(status)) == .storeDenied)
    }
    for status in [errSecInteractionNotAllowed, errSecMissingEntitlement, errSecNotAvailable, errSecInternalError] {
        #expect(!PairingKeyStoreError.failed(status).isDenied)
        #expect(PairingError(.failed(status)) == .storeFailed)
    }
}

@Test func resetForgetsEveryPeerAndMakesANewID() throws {
    let store = MemoryPairingKeyStore()
    let peer = FerryDeviceID()
    let before = try FerryPairing(store: store)
    try before.rememberDeviceName("Phone", for: peer)
    try store.set(Data(repeating: 7, count: 32), for: "peer.\(peer.rawValue.uuidString)")
    #expect(try before.trustedDeviceIDs() == [peer])

    try FerryPairing.reset(store)
    #expect(try store.accounts().isEmpty)

    let after = try FerryPairing(store: store)
    #expect(after.localDeviceID != before.localDeviceID)
    #expect(try after.trustedDeviceIDs().isEmpty)
    #expect(try after.deviceName(for: peer) == nil)
}
