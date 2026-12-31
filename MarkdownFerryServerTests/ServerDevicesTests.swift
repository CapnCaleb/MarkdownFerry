import FerryKit
import Foundation
import Security
import Testing
@testable import MarkdownFerryServer

/// A key a device would have left behind by pairing.
private func addPeer(to keys: ServerMemoryKeyStore) throws -> FerryDeviceID {
    let peer = FerryDeviceID()
    try keys.set(Data(repeating: 7, count: 32), for: "peer.\(peer.rawValue.uuidString)")
    try keys.set(Data("iPhone".utf8), for: "name.\(peer.rawValue.uuidString)")
    return peer
}

/// What the session would have been told.
@MainActor
private final class Calls {
    var opened: [FerryDeviceID] = []
    var failures = 0
    var resets = 0
    var unpaired: [FerryDeviceID] = []

    init(_ devices: ServerDevices) {
        devices.onOpen = { [weak self] in self?.opened.append($0.localDeviceID) }
        devices.onFailure = { [weak self] in self?.failures += 1 }
        devices.onReset = { [weak self] in self?.resets += 1 }
        devices.onUnpair = { [weak self] in self?.unpaired.append($0) }
    }
}

@Test
@MainActor
func serverDevicesRelease() async throws {
    weak var weakDevices: ServerDevices?
    do {
        let devices = ServerDevices(keys: ServerMemoryKeyStore())
        weakDevices = devices
        await devices.open()
        #expect(devices.passcode?.digits.count == PairingPasscode.digitCount)
        devices.notePaired()
    }
    #expect(weakDevices == nil)
}

@Test
@MainActor
func serverDevicesReleaseAfterAFailure() async {
    weak var weakDevices: ServerDevices?
    do {
        let keys = ServerMemoryKeyStore()
        keys.refuse(errSecUserCanceled)
        let devices = ServerDevices(keys: keys)
        weakDevices = devices
        await devices.open()
        #expect(devices.access == .denied)
    }
    #expect(weakDevices == nil)
}

@Test(arguments: [
    (errSecUserCanceled, PairingAccess.denied),
    (errSecAuthFailed, .denied),
    (errSecInteractionNotAllowed, .unreadable),
    (errSecMissingEntitlement, .unreadable),
])
@MainActor
func tryAgainRecoversOnceTheKeychainAllowsIt(status: OSStatus, access: PairingAccess) async throws {
    let keys = ServerMemoryKeyStore()
    let peer = try addPeer(to: keys)
    let id = try FerryPairing(store: keys).localDeviceID
    keys.refuse(status)
    let devices = ServerDevices(keys: keys)
    let calls = Calls(devices)

    await devices.open()
    #expect(devices.access == access)
    #expect(devices.passcode == nil)
    #expect(devices.pairing == nil)
    #expect(devices.listenerParameters() == nil)

    await devices.open()
    #expect(devices.access == access)
    #expect(calls.opened.isEmpty)

    keys.allow()
    await devices.open()
    #expect(devices.access == .open)
    #expect(devices.passcode?.digits.count == PairingPasscode.digitCount)
    #expect(devices.trusted == [TrustedDevice(id: peer, name: "iPhone")])
    #expect(devices.listenerParameters() != nil)
    // The same identity, so devices that were paired still are.
    #expect(calls.opened == [id])

    await devices.open()
    #expect(calls.opened.count == 1)
}

/// macOS asks about each item, so the first may be allowed and a later one refused.
@Test(arguments: ["device", "name.", "peer."])
@MainActor
func refusingAnyOneItemIsAFailureThatSaysSo(prefix: String) async throws {
    let keys = ServerMemoryKeyStore()
    _ = try addPeer(to: keys)
    keys.refuse(errSecAuthFailed, accounts: prefix)
    let devices = ServerDevices(keys: keys)
    let calls = Calls(devices)
    await devices.open()
    #expect(devices.access == .denied)
    #expect(devices.trusted.isEmpty)
    #expect(calls.opened.isEmpty)

    keys.allow()
    await devices.open()
    #expect(devices.access == .open)
    #expect(calls.opened.count == 1)
}

@Test
@MainActor
func openingReadsEachItemOnce() async throws {
    let keys = ServerMemoryKeyStore()
    let peer = try addPeer(to: keys)
    _ = try FerryPairing(store: keys)
    let before = keys.reads
    let devices = ServerDevices(keys: keys)
    await devices.open()
    #expect(devices.listenerParameters() != nil)
    devices.remember("iPhone", for: peer)
    // The device id, one name, and one key.
    #expect(keys.reads - before == 3)

    #expect(devices.listenerParameters() != nil)
    #expect(keys.reads - before == 4)
}

@Test
@MainActor
func keysRefusedLaterStopTheListenerAndCanBeRetried() async throws {
    let keys = ServerMemoryKeyStore()
    _ = try addPeer(to: keys)
    let devices = ServerDevices(keys: keys)
    let calls = Calls(devices)
    await devices.open()
    _ = devices.listenerParameters()

    devices.noteHandshakeFailure(.handshakeFailed)
    #expect(devices.access == .open)

    keys.refuse(errSecUserCanceled, accounts: "peer.")
    #expect(devices.listenerParameters() == nil)
    #expect(devices.access == .denied)
    #expect(devices.passcode == nil)
    #expect(calls.failures == 1)

    keys.allow()
    await devices.open()
    #expect(devices.access == .open)

    devices.noteHandshakeFailure(.storeFailed)
    #expect(devices.access == .unreadable)
    #expect(calls.failures == 2)
}

@Test
@MainActor
func resetMakesNewKeysAndForgetsEveryDevice() async throws {
    let keys = ServerMemoryKeyStore()
    let peer = try addPeer(to: keys)
    let id = try FerryPairing(store: keys).localDeviceID
    keys.refuse(errSecAuthFailed, accounts: "name.")
    let devices = ServerDevices(keys: keys)
    let calls = Calls(devices)
    await devices.open()
    #expect(devices.access == .denied)

    // Deleting is refused too, so it is still a failure and nothing was opened.
    await devices.reset()
    #expect(devices.access == .denied)
    #expect(calls.opened.isEmpty)

    keys.allow()
    await devices.reset()
    #expect(devices.access == .open)
    #expect(devices.trusted.isEmpty)
    #expect(devices.passcode != nil)
    #expect(calls.resets == 2)
    #expect(calls.opened.count == 1)
    #expect(calls.opened.first != id)
    #expect(try devices.pairing?.isPaired(with: peer) == false)
    #expect(try keys.accounts() == ["device"])
}

@Test
@MainActor
func unpairForwardsTheDevice() async throws {
    let keys = ServerMemoryKeyStore()
    let peer = try addPeer(to: keys)
    let devices = ServerDevices(keys: keys)
    let calls = Calls(devices)
    await devices.open()
    let code = devices.passcode
    devices.unpair(peer)
    #expect(calls.unpaired == [peer])
    #expect(devices.trusted.isEmpty)
    #expect(devices.passcode == code)
}

@Test
@MainActor
func theSessionReportsRefusedKeysAndRecovers() async throws {
    let saved = try TestDefaults()
    let keys = ServerMemoryKeyStore()
    keys.refuse(errSecUserCanceled)
    let session = ServerSession(
        advertise: false, keys: keys, installID: UUID(), savedFolders: saved.store, savedReviewsFolder: saved.reviewsFolder
    )
    try await eventually { session.devices.access == .denied }
    keys.allow()
    await session.devices.open()
    #expect(session.devices.access == .open)
}

@Test
@MainActor
func shuttingDownLetsGoOfFilesAndRemembersFolders() async throws {
    let saved = try TestDefaults()
    let project = try TestProject()
    try project.write("one", to: ".ferry/one.md")
    try project.write("two", to: "two.md")
    let session = ServerSession(
        advertise: false, keys: ServerMemoryKeyStore(), installID: UUID(), savedFolders: saved.store, savedReviewsFolder: saved.reviewsFolder
    )
    session.folders.watch([project.ferry])
    session.documents.add([project.folder.appending(path: "two.md")])
    await session.reviews.choose(project.ferry)
    try await eventually { session.folders.folders.first?.phase == .watching(count: 1, skipped: []) }
    #expect(session.documents.documents.count == 1)

    session.shutDown()
    #expect(session.documents.documents.isEmpty)
    #expect(await session.reviews.folder.locate() == nil)
    #expect(saved.store.load().count == 1)
    #expect(saved.reviewsFolder.load() != nil)
}
