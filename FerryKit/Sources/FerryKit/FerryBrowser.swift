import Foundation
import Network
import Observation

/// One Mac found on the local network.
public struct DiscoveredMac: Identifiable, Hashable, Sendable {
    public var id: FerryDeviceID { deviceID }
    public let deviceID: FerryDeviceID
    public let name: String
    public let endpoint: NWEndpoint
    /// The same after Reset Pairing on that Mac. Nil when the Mac does not send one.
    public let installID: UUID?
    /// New each time the Mac starts advertising. Nil when the Mac does not send one.
    public let run: String?

    public init(
        deviceID: FerryDeviceID,
        name: String,
        endpoint: NWEndpoint,
        installID: UUID? = nil,
        run: String? = nil
    ) {
        self.deviceID = deviceID
        self.name = name
        self.endpoint = endpoint
        self.installID = installID
        self.run = run
    }
}

/// Browses for Macs advertising ``FerryService/type``.
///
/// Peer-to-peer is on, matching the advertiser, so a viewer can see a Mac on a network
/// that does not forward multicast between Wi-Fi clients. Results without a device id
/// in the TXT record are ignored.
@MainActor
@Observable
public final class FerryBrowser {
    public enum State: Equatable, Sendable {
        case idle
        case ready
        case failed
    }

    public private(set) var macs: [DiscoveredMac] = []
    public private(set) var state: State = .idle

    /// Called after ``macs`` changes: a Mac came, went, or started advertising again.
    @ObservationIgnored public var onChange: @MainActor () -> Void = {}

    /// The browser is cancelled from `deinit`, which is not on the main actor.
    nonisolated private let lifetime = BrowserLifetime()
    @ObservationIgnored private let queue = DispatchQueue(label: "com.caleb.markdownferry.browse")

    public init() {}

    deinit {
        lifetime.stop()
    }

    public func start() {
        guard !lifetime.isRunning else { return }
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: FerryService.type, domain: nil),
            using: parameters
        )
        browser.stateUpdateHandler = { [weak self] newState in
            Task { @MainActor [weak self] in
                self?.apply(newState)
            }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let found = Self.discovered(in: results)
            Task { @MainActor [weak self] in
                guard let self, macs != found else { return }
                macs = found
                onChange()
            }
        }
        lifetime.store(browser)
        browser.start(queue: queue)
    }

    public func stop() {
        lifetime.stop()
        macs = []
        state = .idle
    }

    private func apply(_ newState: NWBrowser.State) {
        switch newState {
        case .ready:
            state = .ready
        case .failed:
            state = .failed
        case .cancelled:
            state = .idle
        case .setup, .waiting:
            break
        @unknown default:
            break
        }
    }

    nonisolated private static func discovered(in results: Set<NWBrowser.Result>) -> [DiscoveredMac] {
        results.compactMap { result in
            guard case .bonjour(let record) = result.metadata,
                  let deviceID = FerryService.deviceID(in: record),
                  case .service(let name, _, _, _) = result.endpoint
            else { return nil }
            return DiscoveredMac(
                deviceID: deviceID,
                name: name,
                endpoint: result.endpoint,
                installID: FerryService.installID(in: record),
                run: record[FerryService.runKey]
            )
        }
        .sorted { lhs, rhs in
            if lhs.name == rhs.name {
                return lhs.id.rawValue.uuidString < rhs.id.rawValue.uuidString
            }
            return lhs.name < rhs.name
        }
    }
}

/// Holds the `NWBrowser` so `deinit` can cancel it without touching main-actor state.
private final class BrowserLifetime: @unchecked Sendable {
    private let lock = NSLock()
    private var browser: NWBrowser?

    var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return browser != nil
    }

    func store(_ browser: NWBrowser) {
        lock.lock()
        let previous = self.browser
        self.browser = browser
        lock.unlock()
        previous?.stateUpdateHandler = nil
        previous?.browseResultsChangedHandler = nil
        previous?.cancel()
    }

    func stop() {
        lock.lock()
        let browser = self.browser
        self.browser = nil
        lock.unlock()
        browser?.stateUpdateHandler = nil
        browser?.browseResultsChangedHandler = nil
        browser?.cancel()
    }
}
