#if DEBUG
import AppKit
import FerryKit
import Synchronization
import notify

/// Launch arguments that put the server in a known state, for screenshots. Release builds do not have this file.
///
/// `open --stdout <file> MarkdownFerryServer.app --args -MFVendName PLAN.md -MFVendText "# Plan" -MFCaptureWindow YES`
/// vends that text, then writes the server window to standard output as one line of base64 PNG each time
/// `notifyutil -p com.caleb.markdownferry.server.capture` is run. Nothing is polled. The sandbox keeps other
/// processes out of the app's container, which is why neither one is a path.
///
/// `-MFMemoryKeys <device id>` keeps pairing keys in memory, for a server with that id. The keychain refuses a build that has no provisioning profile.
enum DebugServerFixture {
    private static let captureNotification = "com.caleb.markdownferry.server.capture"
    private static var token: Int32 = 0

    static func makeSession() -> ServerSession {
        guard let id = UserDefaults.standard.string(forKey: "MFMemoryKeys") else { return ServerSession() }
        return ServerSession(keys: DebugKeyStore(deviceID: id))
    }

    static func start(_ session: ServerSession) {
        let defaults = UserDefaults.standard
        guard token == 0, defaults.bool(forKey: "MFCaptureWindow") else { return }
        notify_register_dispatch(captureNotification, &token, .main) { _ in
            MainActor.assumeIsolated { capture() }
        }
        guard let name = defaults.string(forKey: "MFVendName"), let text = defaults.string(forKey: "MFVendText") else { return }
        let file = URL.temporaryDirectory.appending(path: name)
        guard (try? Data(text.utf8).write(to: file)) != nil else { return }
        session.documents.add([file])
    }

    private static func capture() {
        guard let view = NSApp.windows.first(where: { $0.title == "MarkdownFerry" && $0.isVisible })?.contentView?.superview,
              let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: picture)
        guard let png = picture.representation(using: .png, properties: [:]) else { return }
        FileHandle.standardOutput.write(png.base64EncodedData() + Data("\n".utf8))
    }
}

nonisolated private final class DebugKeyStore: PairingKeyStore {
    private let values: Mutex<[String: Data]>

    init(deviceID: String) {
        values = Mutex(["device": Data(deviceID.utf8)])
    }

    func data(for account: String) throws(PairingKeyStoreError) -> Data? {
        values.withLock { $0[account] }
    }

    func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        values.withLock { $0[account] = data }
    }

    func remove(_ account: String) throws(PairingKeyStoreError) {
        values.withLock { $0[account] = nil }
    }

    func accounts() throws(PairingKeyStoreError) -> [String] {
        values.withLock { Array($0.keys) }
    }
}
#endif
