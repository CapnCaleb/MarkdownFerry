#if os(macOS)
import Foundation
import Testing
@testable import FerryKit

/// The real login keychain, under a service made for one test. This Mac's pairings are not touched.
///
/// `swift test` has no provisioning profile, like the menu bar app, so it fails the way that app did
/// if the store goes back to the data-protection keychain.
@Test func theMacKeychainKeepsPairingsWithoutAProvisioningProfile() throws {
    let service = "com.caleb.markdownferry.pairing.tests.\(UUID().uuidString)"
    let store = KeychainPairingKeyStore(service: service)
    defer { for account in (try? store.accounts()) ?? [] { try? store.remove(account) } }

    #expect(try store.accounts().isEmpty)
    #expect(try store.data(for: "missing") == nil)

    let peer = FerryDeviceID()
    let first = try FerryPairing(store: store)
    try first.rememberDeviceName("Phone", for: peer)

    let reopened = try FerryPairing(store: KeychainPairingKeyStore(service: service))
    #expect(reopened.localDeviceID == first.localDeviceID)
    #expect(try reopened.deviceName(for: peer) == "Phone")

    try store.set(Data([1]), for: "item")
    try store.set(Data([2]), for: "item")
    #expect(try store.data(for: "item") == Data([2]))
    #expect(try store.accounts().contains("item"))
    try store.remove("item")
    try store.remove("item")
    #expect(try store.data(for: "item") == nil)
}

@Test func resetDeletesOnlyItsOwnServiceFromTheMacKeychain() throws {
    let prefix = "com.caleb.markdownferry.pairing.tests.\(UUID().uuidString)"
    let store = KeychainPairingKeyStore(service: prefix)
    let other = KeychainPairingKeyStore(service: prefix + ".other")
    defer {
        try? FerryPairing.reset(store)
        try? FerryPairing.reset(other)
    }
    let before = try FerryPairing(store: store)
    try before.rememberDeviceName("Phone", for: FerryDeviceID())
    let untouched = try FerryPairing(store: other)

    try FerryPairing.reset(store)
    #expect(try store.accounts().isEmpty)
    #expect(try FerryPairing(store: store).localDeviceID != before.localDeviceID)
    #expect(try FerryPairing(store: other).localDeviceID == untouched.localDeviceID)
}
#endif
