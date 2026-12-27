import CryptoKit
import Foundation

/// Bytes of one passcode-authenticated pairing exchange.
///
/// The length-prefix framer already frames these payloads. The transcript only names the
/// two devices and carries the long-term key the server just generated. A wrong passcode
/// never gets this far: TLS fails first.
enum PairingTranscript {
    static let magic = Data("FP01".utf8)
    static let helloRole: UInt8 = 1
    static let welcomeRole: UInt8 = 2
    static let confirmRole: UInt8 = 3
    static let deviceIDByteCount = MemoryLayout<uuid_t>.size
    static let sharedKeyByteCount = 32

    struct Hello: Equatable, Sendable {
        let deviceID: FerryDeviceID
    }

    struct Welcome: Sendable {
        let deviceID: FerryDeviceID
        let sharedKey: SymmetricKey
    }

    static func encodeHello(_ hello: Hello) -> Data {
        magic + Data([helloRole]) + hello.deviceID.identity
    }

    static func encodeWelcome(_ welcome: Welcome) -> Data {
        magic + Data([welcomeRole]) + welcome.deviceID.identity + data(from: welcome.sharedKey)
    }

    static func encodeConfirm() -> Data {
        magic + Data([confirmRole])
    }

    static func decodeHello(_ payload: Data) -> Hello? {
        guard let deviceID = deviceID(in: payload, role: helloRole, exactCount: headerCount + deviceIDByteCount) else {
            return nil
        }
        return Hello(deviceID: deviceID)
    }

    static func decodeWelcome(_ payload: Data) -> Welcome? {
        let count = headerCount + deviceIDByteCount + sharedKeyByteCount
        guard let deviceID = deviceID(in: payload, role: welcomeRole, exactCount: count) else {
            return nil
        }
        let keyBytes = payload.suffix(sharedKeyByteCount)
        guard keyBytes.count == sharedKeyByteCount else { return nil }
        return Welcome(deviceID: deviceID, sharedKey: SymmetricKey(data: keyBytes))
    }

    static func isConfirm(_ payload: Data) -> Bool {
        payload.count == headerCount && payload.starts(with: magic) && payload.last == confirmRole
    }

    private static let headerCount = magic.count + 1

    private static func deviceID(in payload: Data, role: UInt8, exactCount: Int) -> FerryDeviceID? {
        guard payload.count == exactCount, payload.starts(with: magic), payload.dropFirst(magic.count).first == role else {
            return nil
        }
        let start = headerCount
        let end = start + deviceIDByteCount
        guard payload.count >= end else { return nil }
        return FerryDeviceID(identity: Data(payload[start..<end]))
    }

    private static func data(from key: SymmetricKey) -> Data {
        key.withUnsafeBytes { Data($0) }
    }
}
