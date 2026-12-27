import Network
import Observation

/// One Mac found on the local network.
public struct DiscoveredMac: Identifiable, Hashable, Sendable {
    public var id: FerryDeviceID { deviceID }
    public let deviceID: FerryDeviceID
    public let name: String
    public let endpoint: NWEndpoint

    public init(deviceID: FerryDeviceID, name: String, endpoint: NWEndpoint) {
        self.deviceID = deviceID
        self.name = name
        self.endpoint = endpoint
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

    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private let queue = DispatchQueue(label: "com.caleb.markdownferry.browse")

    public init() {}

    public func start() {
        guard browser == nil else { return }
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: FerryService.type, domain: nil),
            using: parameters
        )
        browser.stateUpdateHandler = { [weak self] newState in
            Task { @MainActor in
                self?.apply(newState)
            }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let found = Self.discovered(in: results)
            Task { @MainActor in
                self?.macs = found
            }
        }
        browser.start(queue: queue)
        self.browser = browser
    }

    public func stop() {
        browser?.stateUpdateHandler = nil
        browser?.browseResultsChangedHandler = nil
        browser?.cancel()
        browser = nil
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
            return DiscoveredMac(deviceID: deviceID, name: name, endpoint: result.endpoint)
        }
        .sorted { lhs, rhs in
            if lhs.name == rhs.name {
                return lhs.id.rawValue.uuidString < rhs.id.rawValue.uuidString
            }
            return lhs.name < rhs.name
        }
    }
}
