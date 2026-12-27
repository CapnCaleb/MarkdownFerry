import Network
import Observation

/// Advertises this Mac on the local network and accepts connections.
///
/// The service type is ``FerryService/type`` and the instance name is the Mac's name.
/// Peer-to-peer is on, so two devices can meet on a network that isolates Wi-Fi clients.
/// The TXT record carries the device id. Pass a fresh parameter stack from ``FerryPairing``
/// after the set of trusted keys changes; call ``restart()`` so the listener picks it up.
@MainActor
@Observable
public final class FerryAdvertiser {
    public enum State: Equatable, Sendable {
        case idle
        case ready
        case failed
    }

    public private(set) var state: State = .idle

    /// Device id published in the TXT record.
    public let deviceID: FerryDeviceID

    /// Bonjour instance name.
    public let serviceName: String

    /// Called on the main actor each time a listener is created.
    ///
    /// Return nil to refuse to listen, for example when the pairing keys cannot be read.
    @ObservationIgnored public var makeParameters: @MainActor () -> NWParameters?

    /// Called on the main actor with a connection that has not been started.
    @ObservationIgnored public var onConnection: @MainActor (NWConnection) -> Void

    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let queue = DispatchQueue(label: "com.caleb.markdownferry.advertise")

    public init(deviceID: FerryDeviceID, serviceName: String) {
        self.deviceID = deviceID
        self.serviceName = serviceName
        makeParameters = { FerryTransport.parameters() }
        onConnection = { _ in }
    }

    public func start() {
        guard listener == nil else { return }
        generation += 1
        let generation = generation
        guard let parameters = makeParameters() else {
            state = .failed
            return
        }
        parameters.includePeerToPeer = true
        parameters.allowLocalEndpointReuse = true

        let listener: NWListener
        do {
            listener = try NWListener(using: parameters, on: .any)
        } catch {
            state = .failed
            return
        }

        listener.service = NWListener.Service(
            name: serviceName,
            type: FerryService.type,
            domain: nil,
            txtRecord: FerryService.record(deviceID: deviceID)
        )
        listener.stateUpdateHandler = { [weak self] newState in
            Task { @MainActor in
                guard let self, self.generation == generation else { return }
                self.apply(newState)
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in
                guard let self, self.generation == generation else {
                    connection.cancel()
                    return
                }
                self.onConnection(connection)
            }
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    /// Stops the current listener and advertises again with ``makeParameters``.
    public func restart() {
        stop()
        start()
    }

    public func stop() {
        generation += 1
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil
        state = .idle
    }

    private func apply(_ newState: NWListener.State) {
        switch newState {
        case .ready:
            state = .ready
        case .failed:
            state = .failed
        case .cancelled:
            if listener == nil {
                state = .idle
            }
        case .setup, .waiting:
            break
        @unknown default:
            break
        }
    }
}
