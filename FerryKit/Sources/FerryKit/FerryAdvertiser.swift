import Foundation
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

    /// Published beside the device id. It stays the same after Reset Pairing.
    public let installID: UUID?

    /// Bonjour instance name.
    public let serviceName: String

    /// Called on the main actor each time a listener is created.
    ///
    /// Return nil to refuse to listen, for example when the pairing keys cannot be read.
    @ObservationIgnored public var makeParameters: @MainActor () -> NWParameters?

    /// Called on the main actor with a connection that has not been started.
    @ObservationIgnored public var onConnection: @MainActor (NWConnection) -> Void

    /// The listener is cancelled from `deinit`, which is not on the main actor.
    nonisolated private let lifetime = ListenerLifetime()
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let queue = DispatchQueue(label: "com.caleb.markdownferry.advertise")

    public init(deviceID: FerryDeviceID, serviceName: String, installID: UUID? = nil) {
        self.deviceID = deviceID
        self.installID = installID
        self.serviceName = serviceName
        makeParameters = { FerryTransport.parameters() }
        onConnection = { _ in }
    }

    deinit {
        lifetime.stop()
    }

    public func start() {
        guard !lifetime.isRunning else { return }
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
            txtRecord: FerryService.record(deviceID: deviceID, installID: installID, run: UUID().uuidString)
        )
        listener.stateUpdateHandler = { [weak self] newState in
            Task { @MainActor [weak self] in
                guard let self, self.generation == generation else { return }
                self.apply(newState)
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor [weak self] in
                guard let self, self.generation == generation else {
                    connection.cancel()
                    return
                }
                self.onConnection(connection)
            }
        }
        lifetime.store(listener)
        listener.start(queue: queue)
    }

    /// Stops the current listener and advertises again with ``makeParameters``.
    public func restart() {
        stop()
        start()
    }

    public func stop() {
        generation += 1
        lifetime.stop()
        state = .idle
    }

    private func apply(_ newState: NWListener.State) {
        switch newState {
        case .ready:
            state = .ready
        case .failed:
            state = .failed
        case .cancelled:
            if !lifetime.isRunning {
                state = .idle
            }
        case .setup, .waiting:
            break
        @unknown default:
            break
        }
    }
}

/// Holds the `NWListener` so `deinit` can cancel it without touching main-actor state.
private final class ListenerLifetime: @unchecked Sendable {
    private let lock = NSLock()
    private var listener: NWListener?

    var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return listener != nil
    }

    func store(_ listener: NWListener) {
        lock.lock()
        let previous = self.listener
        self.listener = listener
        lock.unlock()
        previous?.stateUpdateHandler = nil
        previous?.newConnectionHandler = nil
        previous?.cancel()
    }

    func stop() {
        lock.lock()
        let listener = self.listener
        self.listener = nil
        lock.unlock()
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
    }
}
