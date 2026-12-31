import FerryKit
import Network
import SwiftUI
import Testing
import UIKit
@testable import MarkdownFerry

/// Pair is one button, in the navigation bar. It was also under the field and floating over the keyboard.
@Test
@MainActor
func pairIsOnlyInTheNavigationBarAndWaitsForSixDigits() async throws {
    let model = MacLibraryModel(
        mac: DiscoveredMac(deviceID: FerryDeviceID(), name: "Office Mac", endpoint: .hostPort(host: "127.0.0.1", port: 9)),
        pairing: try FerryPairing(store: ViewerMemoryKeyStore()),
        deviceName: "iPhone"
    )
    await model.connect()
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(
        rootView: NavigationStack { PasscodeEntryView(model: model, onPaired: {}) }
    )
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    func trailing() -> [UIBarButtonItem] {
        firstSubview(of: UINavigationBar.self, in: window)?.topItem?.trailingItemGroups.flatMap(\.barButtonItems) ?? []
    }
    try await waitFor { trailing().count == 1 && firstSubview(of: UITextField.self, in: window) != nil }
    #expect(trailing().first?.isEnabled == false)

    let field = try #require(firstSubview(of: UITextField.self, in: window))
    #expect(field.inputAccessoryView == nil)
    #expect(firstSubview(of: UIButton.self, in: try #require(field.superview)) == nil)

    model.passcodeDigits = "12345"
    try await Task.sleep(for: .milliseconds(100))
    #expect(trailing().first?.isEnabled == false)
    model.passcodeDigits = "123456"
    try await waitFor { trailing().first?.isEnabled == true }
}

@MainActor
private func waitFor(_ condition: () -> Bool) async throws {
    struct NeverHappened: Error {}
    let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    while !condition() {
        guard ContinuousClock.now < deadline else { throw NeverHappened() }
        try await Task.sleep(for: .milliseconds(20))
    }
}
