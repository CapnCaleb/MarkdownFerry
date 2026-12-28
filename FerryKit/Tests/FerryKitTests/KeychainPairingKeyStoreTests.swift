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
#endif
