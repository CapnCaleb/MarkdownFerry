import Foundation
import Network
import Observation

/// One viewer's connection to one Mac: passcode or stored key, then the document list.
///
/// The text of a document is not kept here. ``fetch(_:)`` reads it from the Mac and returns it.
/// Added, changed, and removed notices update ``listings`` and any handlers. Nothing is polled.
///
/// A paired Mac that cannot be reached is ``Failure/unreachable``. It asks for a passcode only when the Mac
/// answered and refused the stored key. ``noteAdvertised(_:)`` is what connects again when the Mac is back.
@MainActor
@Observable
public final class FerryMacLink {
    public enum Failure: Equatable, Sendable {
        /// The Mac answered the passcode with something that was not a pairing.
        case handshake
        /// The pairing store could not be read or written.
        case unavailable
        /// The Mac did not answer, or the connection dropped. The pairing is untouched.
        case unreachable
        /// The passcode unlocked a different Mac than the one that was selected.
        case wrongMac
        /// The Mac runs a build that speaks another protocol version.
        case version
    }

    public enum State: Equatable, Sendable {
        case idle
        case connecting
        case needsPasscode
        case connected
        case failed(Failure)
    }

    /// Why the passcode field is showing.
    public enum PasscodePrompt: Equatable, Sendable {
        case firstTime
        case storedKeyRejected
        case wrongCode
    }

    public let macID: FerryDeviceID
    public private(set) var endpoint: NWEndpoint
    public private(set) var state: State = .idle
    public private(set) var listings: [DocumentListing] = []
    public private(set) var passcodePrompt: PasscodePrompt?

    /// The advertisement in effect. Nil while the Mac is not on the network.
    @ObservationIgnored private var advertised: DiscoveredMac?
    /// The Mac started advertising again while an attempt was running, so that attempt may have been too early.
    @ObservationIgnored private var advertisedDuringAttempt = false
    /// One silent reconnect for each connection someone or something asked for, so a Mac that keeps hanging up
    /// is not called back forever.
    @ObservationIgnored private var mayReconnect = false
    @ObservationIgnored private let pairing: FerryPairing
    @ObservationIgnored private let deviceName: String
    @ObservationIgnored private var client: FerryDocumentClient?
    @ObservationIgnored private var settling: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var handlers: [UUID: @MainActor (FerryDocumentNotice) -> Void] = [:]

    public init(macID: FerryDeviceID, endpoint: NWEndpoint, pairing: FerryPairing, deviceName: String) {
        self.macID = macID
        self.endpoint = endpoint
        self.pairing = pairing
        self.deviceName = deviceName
    }

    /// A stored key exists for this Mac.
    public var hasStoredKey: Bool {
        (try? pairing.isPaired(with: macID)) ?? false
    }

    /// Connects with the stored key, or stops at ``State/needsPasscode`` when there is no key.
    ///
    /// A Mac that is already connected, connecting, or waiting for a passcode is left as it is.
    public func connect() async {
        switch state {
        case .connected, .connecting, .needsPasscode:
            return
        case .idle, .failed:
            break
        }
        mayReconnect = true
        await attempt()
        await catchUp()
    }

    /// Tries again when the Mac came back too late for the attempt that just failed.
    /// Each round needs a new advertisement, so this ends.
    private func catchUp() async {
        while state == .failed(.unreachable), advertisedDuringAttempt {
            await attempt()
        }
    }

    private func attempt() async {
        advertisedDuringAttempt = false
        state = .connecting
        defer { settle() }
        passcodePrompt = nil
        do {
            guard try pairing.isPaired(with: macID) else {
                askForPasscode(.firstTime)
                return
            }
        } catch {
            state = .failed(.unavailable)
            return
        }
        do {
            try await openTrusted()
            state = .connected
        } catch {
            closeClient()
            switch error {
            case .keyRejected:
                askForPasscode(.storedKeyRejected)
            case .notPaired:
                askForPasscode(.firstTime)
            default:
                state = .failed(Self.failure(for: error))
            }
        }
    }

    private func askForPasscode(_ prompt: PasscodePrompt) {
        state = .needsPasscode
        passcodePrompt = prompt
    }

    private static func failure(for error: FerryClientError) -> Failure {
        switch error {
        case .storeFailed: .unavailable
        case .unsupportedVersion: .version
        case .wrongMac: .wrongMac
        case .handshakeFailed: .handshake
        default: .unreachable
        }
    }

    /// Proves `passcode`, stores the key, and loads the list.
    public func pair(_ passcode: PairingPasscode) async {
        await prove(passcode)
        await catchUp()
    }

    private func prove(_ passcode: PairingPasscode) async {
        closeClient()
        advertisedDuringAttempt = false
        mayReconnect = true
        state = .connecting
        defer { settle() }
        passcodePrompt = nil
        do {
            try await openPasscode(passcode)
            state = .connected
        } catch {
            closeClient()
            switch error {
            case .keyRejected, .invalidPasscode:
                askForPasscode(.wrongCode)
            default:
                state = .failed(Self.failure(for: error))
            }
        }
    }

    /// Tries ``connect()`` again after a failure.
    public func retry() async {
        guard state != .connecting else { return }
        closeClient()
        state = .idle
        await connect()
    }

    /// The app is in front again. A connection that did not survive the background is opened again.
    ///
    /// Someone may have gone to look at the code, so a passcode that is being typed is left alone.
    public func resume() async {
        switch state {
        case .connected:
            await refresh()
            if case .failed = state { await retry() }
        case .failed:
            await retry()
        case .idle, .connecting, .needsPasscode:
            break
        }
    }

    /// Takes what the browser says about this Mac: how it is advertised now, or nil when it is gone.
    ///
    /// A Mac that is back is tried again. This is the only automatic retry, so nothing runs while it is away.
    public func noteAdvertised(_ mac: DiscoveredMac?) {
        guard mac != advertised else { return }
        advertised = mac
        guard let mac else {
            // The stored key is all there is to go on until the Mac is back and refuses it again.
            if state == .needsPasscode, hasStoredKey {
                passcodePrompt = nil
                state = .failed(.unreachable)
            }
            return
        }
        endpoint = mac.endpoint
        switch state {
        case .idle:
            break
        case .connecting:
            advertisedDuringAttempt = true
        case .connected, .failed:
            Task { [weak self] in await self?.resume() }
        case .needsPasscode:
            guard hasStoredKey else { break }
            Task { [weak self] in await self?.retry() }
        }
    }

    /// Loads the list again while connected. A failure marks the link disconnected and keeps the rows.
    public func refresh() async {
        guard state == .connected, let client else { return }
        do {
            let rows = try await client.list()
            if rows != listings {
                listings = rows
            }
        } catch {
            guard state == .connected else { return }
            state = .failed(.unreachable)
        }
    }

    /// Reads one document. Someone asked for it, so a paired Mac that could not be reached is tried again first.
    public func fetch(_ id: DocumentID) async throws(FerryClientError) -> DocumentBody {
        await settled()
        if case .failed = state, hasStoredKey { await retry() }
        guard let client, state == .connected else { throw .connectionClosed }
        return try await client.fetch(id)
    }

    /// Delivers `review` to this Mac and returns once the Mac has saved it.
    ///
    /// A connection that dropped, which is what backgrounding does, is opened again with the stored key.
    /// That happens once. The same review id is sent again, so the Mac cannot end up with two copies.
    public func send(_ review: Review) async throws(FerryClientError) {
        await settled()
        var dropped: FerryDocumentClient?
        if state == .connected, let client {
            do {
                try await client.send(review)
                return
            } catch {
                guard error == .connectionClosed || error == .connectionFailed else { throw error }
                dropped = client
            }
        }
        // Another window may already have opened a new connection. Use it instead of closing it.
        await settled()
        if state != .connected || client === dropped {
            guard hasStoredKey else { throw .notPaired }
            await retry()
        }
        guard let client, state == .connected else {
            throw state == .failed(.version) ? .unsupportedVersion : .connectionFailed
        }
        try await client.send(review)
    }

    /// Waits for a connection attempt that is already running.
    private func settled() async {
        guard state == .connecting else { return }
        await withCheckedContinuation { settling.append($0) }
    }

    private func settle() {
        let waiting = settling
        settling = []
        for continuation in waiting {
            continuation.resume()
        }
    }

    /// Deletes the stored key and closes the connection.
    public func unpair() {
        closeClient()
        listings = []
        do {
            try pairing.unpair(macID)
            passcodePrompt = nil
            // A Mac that is away has no code to show. It asks once it is back.
            if advertised == nil, state == .failed(.unreachable) { return }
            askForPasscode(.firstTime)
        } catch {
            state = .failed(.unavailable)
        }
    }

    /// Adds a notice handler. The token removes it.
    @discardableResult
    public func addNoticeHandler(_ handler: @escaping @MainActor (FerryDocumentNotice) -> Void) -> UUID {
        let id = UUID()
        handlers[id] = handler
        return id
    }

    public func removeNoticeHandler(_ id: UUID) {
        handlers[id] = nil
    }

    private func openTrusted() async throws(FerryClientError) {
        let parameters: NWParameters
        do {
            parameters = try pairing.trustedParameters(for: macID)
        } catch {
            throw FerryClientError(error)
        }
        let connection = NWConnection(to: endpoint, using: parameters)
        do {
            try await pairing.connectTrusted(on: connection)
            try await begin(connection)
        } catch let error as FerryClientError {
            connection.cancel()
            throw error
        } catch let error as PairingError {
            connection.cancel()
            throw FerryClientError(error)
        } catch {
            connection.cancel()
            throw .connectionFailed
        }
    }

    private func openPasscode(_ passcode: PairingPasscode) async throws(FerryClientError) {
        let parameters: NWParameters
        do {
            parameters = try pairing.passcodeParameters(passcode)
        } catch {
            throw FerryClientError(error)
        }
        let connection = NWConnection(to: endpoint, using: parameters)
        do {
            let answered = try await pairing.provePasscode(on: connection)
            guard answered == macID else {
                connection.cancel()
                try? pairing.unpair(answered)
                throw FerryClientError.wrongMac
            }
            try await begin(connection)
        } catch let error as FerryClientError {
            connection.cancel()
            throw error
        } catch let error as PairingError {
            connection.cancel()
            throw FerryClientError(error)
        } catch {
            connection.cancel()
            throw .connectionFailed
        }
    }

    private func begin(_ connection: NWConnection) async throws(FerryClientError) {
        closeClient()
        let client = FerryDocumentClient(connection: connection, deviceName: deviceName)
        client.onNotice = { [weak self, weak client] notice in
            guard let self else { return }
            if let client {
                self.listings = client.listings
            }
            self.broadcast(notice)
        }
        client.onClose = { [weak self] in
            self?.noteClosed()
        }
        self.client = client
        do {
            try await client.start()
        } catch {
            closeClient()
            throw error
        }
        listings = client.listings
    }

    private func noteClosed() {
        guard client != nil, state == .connected else { return }
        state = .failed(.unreachable)
        // The Mac may only have dropped this one connection. When it also withdrew, wait until it is back.
        guard advertised != nil, mayReconnect else { return }
        mayReconnect = false
        Task { [weak self] in
            guard let self, state == .failed(.unreachable) else { return }
            closeClient()
            await attempt()
            await catchUp()
        }
    }

    private func broadcast(_ notice: FerryDocumentNotice) {
        let current = Array(handlers.values)
        for handler in current {
            handler(notice)
        }
    }

    private func closeClient() {
        let current = client
        client = nil
        current?.close()
    }
}
