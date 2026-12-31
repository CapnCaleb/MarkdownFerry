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
/// `-MFDropPasteboard <name>` drops the files and folders on that named pasteboard onto the window each time
/// `notifyutil -p com.caleb.markdownferry.server.drop` is run. A pasteboard carries sandbox access to what is on it,
/// as a drag does, so this takes the same path as a drop from Finder. `com.caleb.markdownferry.server.unwatch` stops
/// watching the folders on it.
///
/// With it, `com.caleb.markdownferry.server.reviewsfolder` makes the folder on that pasteboard the reviews folder, as
/// the open panel would, or forgets the reviews folder when the pasteboard is empty.
///
/// `-MFMemoryKeys <device id>` keeps pairing keys in memory, for a server with that id that leaves this Mac's real pairings alone.
/// `-MFKeychainFailures <count>` makes the first requests to that store fail, as if the Keychain refused them with
/// `-MFKeychainStatus <OSStatus>`, written without its minus sign. Without it the status is a dismissed question.
///
/// A server with keys in memory never uses this Mac's real install id, so a phone does not take it for the real one after
/// a reset. `-MFInstallID <uuid>` gives it one, which is how two runs with different device ids look like one Mac that was reset.
///
/// `-MFKeepMemoryKeys YES` puts those keys in UserDefaults as well, so a device that paired is still paired after the
/// server is quit and opened again. They only work with the made-up device id.
///
/// `-MFHidePasscode YES` covers the passcode, for a screenshot.
///
/// The app that hosts the unit tests uses keys in memory and does not advertise, so running them never asks for the
/// real ones.
enum DebugServerFixture {
    private static let captureNotification = "com.caleb.markdownferry.server.capture"
    private static let dropNotification = "com.caleb.markdownferry.server.drop"
    private static var token: Int32 = 0
    private static let unwatchNotification = "com.caleb.markdownferry.server.unwatch"
    private static var dropToken: Int32 = 0
    private static var unwatchToken: Int32 = 0
    private static let reviewsFolderNotification = "com.caleb.markdownferry.server.reviewsfolder"
    private static var reviewsFolderToken: Int32 = 0

    static var hidesPasscode: Bool { UserDefaults.standard.bool(forKey: "MFHidePasscode") }

    static func makeSession() -> ServerSession {
        let defaults = UserDefaults.standard
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return ServerSession(advertise: false, keys: DebugKeyStore(deviceID: UUID().uuidString), installID: UUID())
        }
        guard let id = defaults.string(forKey: "MFMemoryKeys") else { return ServerSession() }
        let given = defaults.integer(forKey: "MFKeychainStatus")
        let status = given == 0 ? errSecUserCanceled : -OSStatus(given)
        return ServerSession(
            keys: DebugKeyStore(deviceID: id, failures: defaults.integer(forKey: "MFKeychainFailures"), status: status, keeps: defaults.bool(forKey: "MFKeepMemoryKeys")),
            installID: defaults.string(forKey: "MFInstallID").flatMap(UUID.init(uuidString:)) ?? UUID()
        )
    }

    static func start(_ session: ServerSession) {
        let defaults = UserDefaults.standard
        if dropToken == 0, let name = defaults.string(forKey: "MFDropPasteboard") {
            notify_register_dispatch(dropNotification, &dropToken, .main) { _ in
                MainActor.assumeIsolated { drop(from: NSPasteboard(name: .init(name)), on: session) }
            }
            notify_register_dispatch(unwatchNotification, &unwatchToken, .main) { _ in
                MainActor.assumeIsolated {
                    let paths = urls(on: NSPasteboard(name: .init(name))).map { VendedFileRules.identity(of: $0 as URL) }
                    for folder in session.folders.folders where paths.contains(folder.path) {
                        session.folders.stop(folder.id)
                    }
                }
            }
        }
        if reviewsFolderToken == 0, let name = defaults.string(forKey: "MFDropPasteboard") {
            notify_register_dispatch(reviewsFolderNotification, &reviewsFolderToken, .main) { _ in
                MainActor.assumeIsolated {
                    guard let folder = urls(on: NSPasteboard(name: .init(name))).first as URL? else {
                        session.reviews.folder.forget()
                        return
                    }
                    Task { await session.reviews.choose(folder) }
                }
            }
        }
        guard token == 0, defaults.bool(forKey: "MFCaptureWindow") else { return }
        notify_register_dispatch(captureNotification, &token, .main) { _ in
            MainActor.assumeIsolated { capture() }
        }
        guard let name = defaults.string(forKey: "MFVendName"), let text = defaults.string(forKey: "MFVendText") else { return }
        let file = URL.temporaryDirectory.appending(path: name)
        guard (try? Data(text.utf8).write(to: file)) != nil else { return }
        session.documents.add([file])
    }

    private static func drop(from pasteboard: NSPasteboard, on session: ServerSession) {
        _ = session.receive(urls(on: pasteboard).map { NSItemProvider(object: $0) })
    }

    private static func urls(on pasteboard: NSPasteboard) -> [NSURL] {
        pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [NSURL] ?? []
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
    private let failuresLeft: Mutex<Int>
    private let status: OSStatus

    /// Where the keys are kept for the next launch. Nil keeps them only in memory.
    private let keptKey: String?

    init(deviceID: String, failures: Int = 0, status: OSStatus = errSecSuccess, keeps: Bool = false) {
        let keptKey = keeps ? "DebugKeys.\(deviceID)" : nil
        self.keptKey = keptKey
        let kept = keptKey.flatMap { UserDefaults.standard.dictionary(forKey: $0) as? [String: Data] }
        values = Mutex(kept ?? ["device": Data(deviceID.utf8)])
        failuresLeft = Mutex(failures)
        self.status = status
    }

    func data(for account: String) throws(PairingKeyStoreError) -> Data? {
        try failIfAsked()
        return values.withLock { $0[account] }
    }

    func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        try failIfAsked()
        change { $0[account] = data }
    }

    func remove(_ account: String) throws(PairingKeyStoreError) {
        change { $0[account] = nil }
    }

    func accounts() throws(PairingKeyStoreError) -> [String] {
        values.withLock { Array($0.keys) }
    }

    private func change(_ body: (inout [String: Data]) -> Void) {
        let changed = values.withLock { values in
            body(&values)
            return values
        }
        if let keptKey { UserDefaults.standard.set(changed, forKey: keptKey) }
    }

    private func failIfAsked() throws(PairingKeyStoreError) {
        let fails = failuresLeft.withLock { left in
            guard left > 0 else { return false }
            left -= 1
            return true
        }
        if fails {
            throw .failed(status)
        }
    }
}
#endif
