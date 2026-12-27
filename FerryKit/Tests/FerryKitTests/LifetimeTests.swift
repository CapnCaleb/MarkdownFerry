import Foundation
import Network
import Testing
@testable import FerryKit

@Test
@MainActor
func browserReleasesAfterItStarts() async {
    weak var weakBrowser: FerryBrowser?
    do {
        let browser = FerryBrowser()
        weakBrowser = browser
        browser.start()
        browser.stop()
    }
    #expect(await released { weakBrowser == nil })
}

@Test
@MainActor
func browserReleasesWhenDroppedWhileRunning() async {
    weak var weakBrowser: FerryBrowser?
    do {
        let browser = FerryBrowser()
        weakBrowser = browser
        browser.start()
    }
    #expect(await released { weakBrowser == nil })
}

@Test
@MainActor
func advertiserReleasesAfterItStarts() async {
    weak var weakAdvertiser: FerryAdvertiser?
    do {
        let advertiser = FerryAdvertiser(deviceID: FerryDeviceID(), serviceName: "Ferry")
        weakAdvertiser = advertiser
        advertiser.start()
        advertiser.stop()
    }
    #expect(await released { weakAdvertiser == nil })
}

@Test
@MainActor
func advertiserReleasesWhenDroppedWhileRunning() async {
    weak var weakAdvertiser: FerryAdvertiser?
    do {
        let advertiser = FerryAdvertiser(deviceID: FerryDeviceID(), serviceName: "Ferry")
        weakAdvertiser = advertiser
        advertiser.start()
    }
    #expect(await released { weakAdvertiser == nil })
}

@Test
@MainActor
func connectionReleasesAfterStart() async {
    weak var weakConnection: FerryConnection?
    do {
        let connection = FerryConnection(to: .hostPort(host: "127.0.0.1", port: 9))
        connection.start()
        weakConnection = connection
    }
    #expect(await released { weakConnection == nil })
}

@Test
func pairingReleases() throws {
    weak var weakPairing: FerryPairing?
    do {
        let pairing = try FerryPairing(store: MemoryPairingKeyStore())
        weakPairing = pairing
        _ = pairing.localDeviceID
    }
    #expect(weakPairing == nil)
}

/// True once `gone` is true. The check does not keep the object alive between tries.
@MainActor
private func released(_ gone: @MainActor () -> Bool) async -> Bool {
    if gone() { return true }
    for _ in 0..<20 {
        try? await Task.sleep(for: .milliseconds(10))
        if gone() { return true }
    }
    return false
}