import CryptoKit
import Foundation
import Network
import Security
import Synchronization

/// Six decimal digits the Mac shows and the viewer types.
///
/// The passcode is not the long-term key. It only unlocks the first TLS handshake.
/// A later connection uses the key stored after that handshake.
public struct PairingPasscode: Hashable, Sendable, CustomStringConvertible {
    /// Digits in a passcode, including any leading zeros.
    public static let digitCount = 6

    /// The passcode, always ``digitCount`` decimal digits.
    public let digits: String

    public init(digits: String) throws(PairingError) {
        guard digits.count == Self.digitCount, digits.allSatisfy(Self.isDecimalDigit) else {
            throw .invalidPasscode
        }
        self.digits = digits
    }

    public static func generate() -> PairingPasscode {
        let value = Int.random(in: 0..<span)
        let raw = String(value)
        let padded = String(repeating: "0", count: digitCount - raw.count) + raw
        return PairingPasscode(unchecked: padded)
    }

    public var description: String { digits }

    private static let span: Int = (0..<digitCount).reduce(1) { partial, _ in partial * 10 }

    private init(unchecked digits: String) {
        self.digits = digits
    }

    private static func isDecimalDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }
}

/// Failures while proving a passcode or remembering a peer.
public enum PairingError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The digits are not a passcode.
    case invalidPasscode
    /// This device has no stored key for that peer.
    case notPaired
    /// The other side answered, and what it said was not a pairing transcript.
    case handshakeFailed
    /// The other side answered and refused the key or the passcode. Nothing else is reported this way.
    case keyRejected
    /// Nothing answered, or the connection dropped before the handshake was over. This says nothing about the key.
    case unreachable
    /// The key store could not read or write.
    case storeFailed
    /// Someone was asked to let this app use its keys, and said no or dismissed the question.
    case storeDenied

    init(_ error: PairingKeyStoreError) {
        self = error.isDenied ? .storeDenied : .storeFailed
    }

    public var description: String {
        switch self {
        case .invalidPasscode:
            "The passcode is not \(PairingPasscode.digitCount) digits."
        case .notPaired:
            "This device is not paired."
        case .handshakeFailed:
            "The pairing handshake failed."
        case .keyRejected:
            "The other device does not accept this key."
        case .unreachable:
            "The other device did not answer."
        case .storeFailed:
            "The pairing keys could not be read or stored."
        case .storeDenied:
            "Access to the pairing keys was denied."
        }
    }
}

/// What a listener learned once TLS was up.
///
/// `.paired` means the transcript finished and the long-term key is stored.
/// `.trusted` means the peer already presented its stored key. No transcript bytes were read,
/// so the caller can hand the same connection to ``FerryConnection``.
public enum FerryAdmission: Equatable, Sendable {
    case paired(FerryDeviceID)
    case trusted(FerryDeviceID)
}

/// Proves a passcode once, then keeps a long-term key per peer.
///
/// The keychain owner stores the bytes. This type decides what they mean: the local device id,
/// the passcode-derived TLS key, and the random key shared with one peer.
public final class FerryPairing: Sendable {
    private let store: any PairingKeyStore

    /// This install's id. Created on first use and then read back from the store.
    public let localDeviceID: FerryDeviceID

    public init(store: any PairingKeyStore) throws(PairingError) {
        self.store = store
        if let existing = try Self.readDeviceID(from: store) {
            localDeviceID = existing
        } else {
            let created = FerryDeviceID()
            try Self.writeDeviceID(created, to: store)
            localDeviceID = created
        }
    }

    /// Listener stack: the current passcode, plus one key for every already-paired peer.
    ///
    /// Rebuild the listener after a new pair or an unpair. The parameters object is copied
    /// when the listener starts, so a later change to the store is not visible to it.
    public func listenerParameters(passcode: PairingPasscode) throws(PairingError) -> NWParameters {
        var materials = [FerryTLS.Material(key: FerryTLS.passcodeKey(passcode), identity: FerryTLS.passcodeIdentity)]
        for peer in try trustedDeviceIDs() {
            guard let key = try sharedKey(for: peer) else { continue }
            materials.append(FerryTLS.Material(key: key, identity: peer.pskIdentity))
        }
        return try FerryTLS.parameters(materials: materials, offer: nil, serverName: nil)
    }

    /// Viewer stack for a first connection. TLS uses a key derived from `passcode`.
    public func passcodeParameters(_ passcode: PairingPasscode) throws(PairingError) -> NWParameters {
        try passcodeParameters(passcode, onChallenge: {})
    }

    private func passcodeParameters(
        _ passcode: PairingPasscode,
        onChallenge: @escaping @Sendable () -> Void
    ) throws(PairingError) -> NWParameters {
        let material = FerryTLS.Material(key: FerryTLS.passcodeKey(passcode), identity: FerryTLS.passcodeIdentity)
        return try FerryTLS.parameters(
            materials: [material],
            offer: FerryTLS.passcodeIdentity,
            serverName: FerryTLS.pairingServerName,
            onChallenge: onChallenge
        )
    }

    /// Starts a connection that already uses ``trustedParameters(for:)``.
    ///
    /// Reads no application bytes. The connection stays open so the caller can hand it to
    /// ``FerryConnection``. `connection` must not be started yet.
    public func connectTrusted(on connection: NWConnection) async throws(PairingError) {
        try await PairingChannel.ready(connection)
    }

    /// Connects to a Mac this device has paired with, and returns the connection once the Mac has accepted the key.
    ///
    /// ``PairingError/keyRejected`` means the Mac itself said no. Anything else that goes wrong on the way
    /// is ``PairingError/unreachable``.
    public func openTrusted(to endpoint: NWEndpoint, server: FerryDeviceID) async throws(PairingError) -> NWConnection {
        guard let key = try sharedKey(for: server) else { throw .notPaired }
        return try await PairingChannel.open(endpoint) { onChallenge throws(PairingError) in
            try self.trustedParameters(key: key, onChallenge: onChallenge)
        }
    }

    /// Pairs with the Mac at `endpoint`. Returns the open connection and the id of the Mac that answered.
    public func openPasscode(
        _ passcode: PairingPasscode,
        to endpoint: NWEndpoint
    ) async throws(PairingError) -> (connection: NWConnection, server: FerryDeviceID) {
        let connection = try await PairingChannel.open(endpoint) { onChallenge throws(PairingError) in
            try self.passcodeParameters(passcode, onChallenge: onChallenge)
        }
        do {
            return (connection, try await exchangeKeys(on: connection))
        } catch {
            connection.cancel()
            throw error
        }
    }

    /// Whether a long-term key for `peer` is stored.
    public func isPaired(with peer: FerryDeviceID) throws(PairingError) -> Bool {
        try sharedKey(for: peer) != nil
    }

    /// The name `peer` sent in hello, if one was stored.
    public func deviceName(for peer: FerryDeviceID) throws(PairingError) -> String? {
        let data: Data?
        do {
            data = try store.data(for: PairingAccount.name(peer))
        } catch {
            throw PairingError(error)
        }
        guard let data else { return nil }
        let name = FerryDeviceName.fitting(String(decoding: data, as: UTF8.self))
        return name.isEmpty ? nil : name
    }

    /// Remembers the name from hello. A blank name is ignored.
    public func rememberDeviceName(_ name: String, for peer: FerryDeviceID) throws(PairingError) {
        let fitted = FerryDeviceName.fitting(name)
        guard !fitted.isEmpty else { return }
        do {
            try store.set(Data(fitted.utf8), for: PairingAccount.name(peer))
        } catch {
            throw PairingError(error)
        }
    }

    /// Viewer stack for a Mac this device has already paired with.
    ///
    /// The PSK identity is this device's id. The Mac's listener selects the key it stored for that id.
    public func trustedParameters(for server: FerryDeviceID) throws(PairingError) -> NWParameters {
        guard let key = try sharedKey(for: server) else {
            throw .notPaired
        }
        return try trustedParameters(key: key, onChallenge: {})
    }

    private func trustedParameters(
        key: SymmetricKey,
        onChallenge: @escaping @Sendable () -> Void
    ) throws(PairingError) -> NWParameters {
        let material = FerryTLS.Material(key: key, identity: localDeviceID.pskIdentity)
        return try FerryTLS.parameters(
            materials: [material],
            offer: localDeviceID.pskIdentity,
            serverName: localDeviceID.rawValue.uuidString,
            onChallenge: onChallenge
        )
    }

    /// Peers that currently have a stored key.
    public func trustedDeviceIDs() throws(PairingError) -> [FerryDeviceID] {
        let accounts: [String]
        do {
            accounts = try store.accounts()
        } catch {
            throw PairingError(error)
        }
        return accounts.compactMap(PairingAccount.peerID)
    }

    /// The install id `peer` advertised, if one was stored. See ``FerryService/installIDKey``.
    public func installID(for peer: FerryDeviceID) throws(PairingError) -> UUID? {
        do {
            return try store.data(for: PairingAccount.install(peer))
                .flatMap { UUID(uuidString: String(decoding: $0, as: UTF8.self)) }
        } catch {
            throw PairingError(error)
        }
    }

    public func rememberInstallID(_ id: UUID, for peer: FerryDeviceID) throws(PairingError) {
        do {
            try store.set(Data(id.uuidString.utf8), for: PairingAccount.install(peer))
        } catch {
            throw PairingError(error)
        }
    }

    /// Forgets how to list `peer` while it is away. Its key stays, so it still connects if it is ever seen again.
    public func forgetDescription(of peer: FerryDeviceID) throws(PairingError) {
        do {
            try store.remove(PairingAccount.name(peer))
            try store.remove(PairingAccount.install(peer))
        } catch {
            throw PairingError(error)
        }
    }

    /// Deletes the long-term key and what was stored about `peer`. The peer then has to pass a new passcode.
    public func unpair(_ peer: FerryDeviceID) throws(PairingError) {
        do {
            try store.remove(PairingAccount.peer(peer))
        } catch {
            throw PairingError(error)
        }
        try forgetDescription(of: peer)
    }

    /// Deletes everything `store` holds: this install's id, and every peer's key and name.
    ///
    /// The next ``init(store:)`` makes a new id, so each peer sees a device it has never paired with.
    public static func reset(_ store: any PairingKeyStore) throws(PairingError) {
        do {
            for account in try store.accounts() {
                try store.remove(account)
            }
        } catch {
            throw PairingError(error)
        }
    }

    /// Accepts one connection on the Mac.
    ///
    /// Starts the connection. A passcode client runs the transcript. A trusted client returns
    /// with the connection still open and no application bytes consumed.
    public func receive(_ connection: NWConnection) async throws(PairingError) -> FerryAdmission {
        try await PairingChannel.ready(connection)
        let name = PairingChannel.serverName(of: connection)
        if name == FerryTLS.pairingServerName {
            let peer = try await acceptPairing(on: connection)
            return .paired(peer)
        }
        if let deviceID = FerryDeviceID(serverName: name) {
            return .trusted(deviceID)
        }
        connection.cancel()
        throw .handshakeFailed
    }

    /// Viewer side of a passcode connection. Stores the Mac's long-term key and returns the Mac's id.
    ///
    /// `connection` must use ``passcodeParameters(_:)`` and must not be started yet.
    @discardableResult
    public func provePasscode(on connection: NWConnection) async throws(PairingError) -> FerryDeviceID {
        try await PairingChannel.ready(connection)
        return try await exchangeKeys(on: connection)
    }

    private func exchangeKeys(on connection: NWConnection) async throws(PairingError) -> FerryDeviceID {
        try await PairingChannel.send(
            PairingTranscript.encodeHello(PairingTranscript.Hello(deviceID: localDeviceID)),
            on: connection
        )
        let payload = try await PairingChannel.receive(on: connection)
        guard let welcome = PairingTranscript.decodeWelcome(payload) else {
            connection.cancel()
            throw .handshakeFailed
        }
        try trust(welcome.deviceID, key: welcome.sharedKey)
        try await PairingChannel.send(PairingTranscript.encodeConfirm(), on: connection)
        return welcome.deviceID
    }

    func sharedKey(for peer: FerryDeviceID) throws(PairingError) -> SymmetricKey? {
        let data: Data?
        do {
            data = try store.data(for: PairingAccount.peer(peer))
        } catch {
            throw PairingError(error)
        }
        guard let data else { return nil }
        guard data.count == FerryTLS.keyByteCount else { throw .storeFailed }
        return SymmetricKey(data: data)
    }

    private func acceptPairing(on connection: NWConnection) async throws(PairingError) -> FerryDeviceID {
        let payload = try await PairingChannel.receive(on: connection)
        guard let hello = PairingTranscript.decodeHello(payload) else {
            connection.cancel()
            throw .handshakeFailed
        }
        let shared = SymmetricKey(size: .bits256)
        try trust(hello.deviceID, key: shared)
        do {
            let welcome = PairingTranscript.Welcome(deviceID: localDeviceID, sharedKey: shared)
            try await PairingChannel.send(PairingTranscript.encodeWelcome(welcome), on: connection)
            let confirm = try await PairingChannel.receive(on: connection)
            guard PairingTranscript.isConfirm(confirm) else {
                throw PairingError.handshakeFailed
            }
            return hello.deviceID
        } catch {
            try? unpair(hello.deviceID)
            connection.cancel()
            if let pairingError = error as? PairingError {
                throw pairingError
            }
            throw .handshakeFailed
        }
    }

    private func trust(_ peer: FerryDeviceID, key: SymmetricKey) throws(PairingError) {
        let bytes = key.withUnsafeBytes { Data($0) }
        guard bytes.count == FerryTLS.keyByteCount else { throw .storeFailed }
        do {
            try store.set(bytes, for: PairingAccount.peer(peer))
        } catch {
            throw PairingError(error)
        }
    }

    private static func readDeviceID(from store: any PairingKeyStore) throws(PairingError) -> FerryDeviceID? {
        let data: Data?
        do {
            data = try store.data(for: PairingAccount.device)
        } catch {
            throw PairingError(error)
        }
        guard let data else { return nil }
        guard let uuid = UUID(uuidString: String(decoding: data, as: UTF8.self)) else {
            throw .storeFailed
        }
        return FerryDeviceID(rawValue: uuid)
    }

    private static func writeDeviceID(_ deviceID: FerryDeviceID, to store: any PairingKeyStore) throws(PairingError) {
        do {
            try store.set(Data(deviceID.rawValue.uuidString.utf8), for: PairingAccount.device)
        } catch {
            throw PairingError(error)
        }
    }
}

private enum PairingAccount {
    static let device = "device"
    static let peerPrefix = "peer."
    static let namePrefix = "name."
    static let installPrefix = "install."

    static func peer(_ id: FerryDeviceID) -> String {
        peerPrefix + id.rawValue.uuidString
    }

    static func name(_ id: FerryDeviceID) -> String {
        namePrefix + id.rawValue.uuidString
    }

    static func install(_ id: FerryDeviceID) -> String {
        installPrefix + id.rawValue.uuidString
    }

    static func peerID(_ account: String) -> FerryDeviceID? {
        guard account.hasPrefix(peerPrefix) else { return nil }
        let raw = String(account.dropFirst(peerPrefix.count))
        guard let uuid = UUID(uuidString: raw) else { return nil }
        return FerryDeviceID(rawValue: uuid)
    }
}

/// TLS 1.2 pre-shared-key options. Network.framework's PSK API is the TLS 1.2 suite.
private enum FerryTLS {
    static let keyByteCount = 32
    static let passcodeIdentity = Data("mdferry.passcode.v1".utf8)
    static let pairingServerName = "mdferry-pair"
    static let passcodeSalt = Data("mdferry.passcode.salt.v1".utf8)
    static let passcodeInfo = Data("mdferry.passcode.psk.v1".utf8)

    struct Material {
        let key: SymmetricKey
        let identity: Data
    }

    static func passcodeKey(_ passcode: PairingPasscode) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: Data(passcode.digits.utf8)),
            salt: passcodeSalt,
            info: passcodeInfo,
            outputByteCount: keyByteCount
        )
    }

    /// `onChallenge` runs when a TLS server has answered and wants the key. It is the first sign that something is there.
    static func parameters(
        materials: [Material],
        offer: Data?,
        serverName: String?,
        onChallenge: @escaping @Sendable () -> Void = {}
    ) throws(PairingError) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let security = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(security, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(security, .TLSv12)
        guard let suite = pskCipherSuite() else { throw .handshakeFailed }
        sec_protocol_options_append_tls_ciphersuite(security, suite)
        // The pre-shared key is the authentication. There is no certificate.
        sec_protocol_options_set_peer_authentication_required(security, false)
        // A resumed session skips the key. Without this, a device that was unpaired could come back on an old one.
        sec_protocol_options_set_tls_resumption_enabled(security, false)
        sec_protocol_options_set_tls_tickets_enabled(security, false)

        for material in materials {
            sec_protocol_options_add_pre_shared_key(
                security,
                try dispatchData(data(from: material.key)),
                try dispatchData(material.identity)
            )
        }

        if let offer {
            let offered = try dispatchData(offer)
            let queue = DispatchQueue(label: "com.caleb.markdownferry.psk")
            sec_protocol_options_set_pre_shared_key_selection_block(security, { _, _, complete in
                onChallenge()
                complete(offered)
            }, queue)
        }

        if let serverName {
            serverName.withCString { name in
                sec_protocol_options_set_tls_server_name(security, name)
            }
        }

        let base = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        base.includePeerToPeer = true
        return FerryTransport.parameters(base: base)
    }

    private static func pskCipherSuite() -> tls_ciphersuite_t? {
        guard let raw = UInt16(exactly: TLS_PSK_WITH_AES_128_GCM_SHA256) else { return nil }
        return tls_ciphersuite_t(rawValue: raw)
    }

    private static func data(from key: SymmetricKey) -> Data {
        key.withUnsafeBytes { Data($0) }
    }

    /// Owns a malloc copy so the TLS stack is not left pointing at a temporary buffer.
    private static func dispatchData(_ data: Data) throws(PairingError) -> __DispatchData {
        let count = data.count
        guard count > 0, let raw = malloc(count) else { throw .handshakeFailed }
        data.copyBytes(to: raw.assumingMemoryBound(to: UInt8.self), count: count)
        let copy = DispatchData(
            bytesNoCopy: UnsafeRawBufferPointer(start: raw, count: count),
            deallocator: .free
        )
        return copy as __DispatchData
    }
}

private enum PairingTiming {
    static let readySeconds = 5
    static let messageSeconds = 5
    /// How long a Mac that has answered gets to accept the key before it is asked at its address.
    static let challengeSeconds = 1
    static let resolveSeconds = 3
}

/// What a connection that is not up yet says about the other side.
enum HandshakeVerdict: Equatable {
    case keyRejected
    case unreachable
    /// Another route may still answer.
    case undecided

    /// The TLS alerts a listener sends when it does not know the key's identity, or knows it with another key.
    ///
    /// They are the only proof that the key was refused. A Mac that is off, asleep, on another network, or
    /// restarting its listener gives a POSIX or DNS error, or nothing at all.
    private static let rejections: Set<OSStatus> = [
        errSSLUnknownPSKIdentity,
        errSSLPeerBadRecordMac, errSSLPeerDecryptError, errSSLPeerDecryptionFail,
        errSSLBadRecordMac, errSSLDecryptionFail,
    ]

    init(waitingOn error: NWError) {
        switch error {
        case .tls(let status):
            self = Self.rejections.contains(status) ? .keyRejected : .unreachable
        case .posix(.ECONNREFUSED), .posix(.ECONNRESET):
            self = .unreachable
        default:
            self = .undecided
        }
    }
}

private enum PairingChannel {
    static let queue = DispatchQueue(label: "com.caleb.markdownferry.pairing")

    /// Connects to `endpoint`, and finds out whether a Mac that does not accept the key is refusing it.
    ///
    /// A connection to a Bonjour name never reports the TLS alert. It goes on preparing, exactly as it does
    /// for a Mac that is not there. A connection to an address reports it at once. So when something answered and
    /// the handshake did not finish, the name is resolved and the address is asked the same question.
    static func open(
        _ endpoint: NWEndpoint,
        parameters: (_ onChallenge: @escaping @Sendable () -> Void) throws(PairingError) -> NWParameters
    ) async throws(PairingError) -> NWConnection {
        let challenge = Challenge()
        let connection = NWConnection(to: endpoint, using: try parameters { challenge.arrive() })
        do {
            try await ready(connection, challenge: challenge)
            return connection
        } catch {
            connection.cancel()
            guard error == .unreachable, challenge.hasArrived, case .service = endpoint else { throw error }
        }
        let direct = NWConnection(to: try await address(of: endpoint), using: try parameters {})
        do {
            try await ready(direct)
            return direct
        } catch {
            direct.cancel()
            throw error
        }
    }

    /// Where a Bonjour name leads now. Nothing is sent on the connection that finds out.
    private static func address(of endpoint: NWEndpoint) async throws(PairingError) -> NWEndpoint {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let probe = NWConnection(to: endpoint, using: parameters)
        defer { probe.cancel() }
        try await ready(probe, seconds: PairingTiming.resolveSeconds)
        guard let address = probe.currentPath?.remoteEndpoint else { throw .unreachable }
        return address
    }

    static func ready(
        _ connection: NWConnection,
        seconds: Int = PairingTiming.readySeconds,
        challenge: Challenge? = nil
    ) async throws(PairingError) {
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let once = HandshakeOnce(continuation)
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        once.succeed()
                    case .failed(let error):
                        once.fail(HandshakeVerdict(waitingOn: error) == .keyRejected ? .keyRejected : .unreachable)
                    case .cancelled:
                        once.fail(.unreachable)
                    case .waiting(let error):
                        // A bad pre-shared key surfaces as waiting with a TLS error, not as failed.
                        switch HandshakeVerdict(waitingOn: error) {
                        case .keyRejected: once.fail(.keyRejected)
                        case .unreachable: once.fail(.unreachable)
                        case .undecided: break
                        }
                    case .setup, .preparing:
                        break
                    @unknown default:
                        break
                    }
                }
                challenge?.whenItArrives {
                    queue.asyncAfter(deadline: .now() + .seconds(PairingTiming.challengeSeconds)) {
                        once.fail(.unreachable)
                    }
                }
                connection.start(queue: queue)
                queue.asyncAfter(deadline: .now() + .seconds(seconds)) {
                    once.fail(.unreachable)
                }
            }
        } catch let error as PairingError {
            throw error
        } catch {
            throw .unreachable
        }
    }

    static func send(_ payload: Data, on connection: NWConnection) async throws(PairingError) {
        let metadata = NWProtocolFramer.Message(definition: LengthPrefixFramer.definition)
        let context = NWConnection.ContentContext(identifier: "ferry.pair", metadata: [metadata])
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                connection.send(
                    content: payload,
                    contentContext: context,
                    isComplete: true,
                    completion: .contentProcessed { error in
                        if error == nil {
                            continuation.resume()
                        } else {
                            continuation.resume(throwing: PairingError.unreachable)
                        }
                    }
                )
            }
        } catch {
            throw .unreachable
        }
    }

    static func receive(on connection: NWConnection) async throws(PairingError) -> Data {
        do {
            return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
                let once = PayloadOnce(continuation)
                connection.receiveMessage { content, _, _, error in
                    guard error == nil, let content else {
                        once.fail(.unreachable)
                        return
                    }
                    once.succeed(content)
                }
                queue.asyncAfter(deadline: .now() + .seconds(PairingTiming.messageSeconds)) {
                    once.fail(.unreachable)
                }
            }
        } catch {
            throw .unreachable
        }
    }

    static func serverName(of connection: NWConnection) -> String? {
        guard let metadata = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata else {
            return nil
        }
        guard let name = sec_protocol_metadata_copy_server_name(metadata.securityProtocolMetadata) else {
            return nil
        }
        defer { free(UnsafeMutableRawPointer(mutating: name)) }
        return String(cString: name)
    }
}

/// Whether a TLS server has asked for the key on a connection. It can ask more than once.
private final class Challenge: Sendable {
    private struct State {
        var hasArrived = false
        var handler: (@Sendable () -> Void)?
    }

    private let state = Mutex(State())

    var hasArrived: Bool { state.withLock(\.hasArrived) }

    /// Set before the connection starts.
    func whenItArrives(_ handler: @escaping @Sendable () -> Void) {
        state.withLock { $0.handler = handler }
    }

    func arrive() {
        let handler = state.withLock { state in
            state.hasArrived = true
            defer { state.handler = nil }
            return state.handler
        }
        handler?()
    }
}

/// Resumes a ready-wait once. The state handler and the timeout can both fire.
private final class HandshakeOnce: @unchecked Sendable {
    private let resumed = Mutex(false)
    private let continuation: CheckedContinuation<Void, any Error>

    init(_ continuation: CheckedContinuation<Void, any Error>) {
        self.continuation = continuation
    }

    func succeed() {
        guard claim() else { return }
        continuation.resume()
    }

    func fail(_ error: PairingError) {
        guard claim() else { return }
        continuation.resume(throwing: error)
    }

    private func claim() -> Bool {
        resumed.withLock { resumed in
            if resumed { return false }
            resumed = true
            return true
        }
    }
}

/// Resumes a payload read once.
private final class PayloadOnce: @unchecked Sendable {
    private let resumed = Mutex(false)
    private let continuation: CheckedContinuation<Data, any Error>

    init(_ continuation: CheckedContinuation<Data, any Error>) {
        self.continuation = continuation
    }

    func succeed(_ data: Data) {
        guard claim() else { return }
        continuation.resume(returning: data)
    }

    func fail(_ error: PairingError) {
        guard claim() else { return }
        continuation.resume(throwing: error)
    }

    private func claim() -> Bool {
        resumed.withLock { resumed in
            if resumed { return false }
            resumed = true
            return true
        }
    }
}
