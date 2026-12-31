import Foundation

/// Stable identity of one install of MarkdownFerry.
///
/// The pairing owner mints this once and stores it in the keychain. It is the Bonjour TXT
/// value on the Mac, and the TLS pre-shared-key identity of a viewer that is already paired.
public struct FerryDeviceID: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: UUID

    public init() {
        rawValue = UUID()
    }

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue.uuidString }

    /// 16 raw UUID bytes, as the pairing transcript carries them.
    var identity: Data {
        withUnsafeBytes(of: rawValue.uuid) { Data($0) }
    }

    /// The trusted-connection PSK identity: the raw bytes, or the UUID as text when one of them is zero.
    ///
    /// The TLS stack ends an identity at its first zero byte, so about one id in sixteen was never recognized and
    /// its device was asked for a code every time. The raw bytes stay for every id they work for, because the
    /// other side may be an earlier version.
    var pskIdentity: Data {
        identity.contains(0) ? Data(rawValue.uuidString.utf8) : identity
    }

    init?(identity: Data) {
        guard identity.count == MemoryLayout<uuid_t>.size else { return nil }
        let uuid = identity.withUnsafeBytes { raw in
            raw.load(as: uuid_t.self)
        }
        self.init(rawValue: UUID(uuid: uuid))
    }

    init?(serverName: String?) {
        guard let serverName, let uuid = UUID(uuidString: serverName) else { return nil }
        self.init(rawValue: uuid)
    }
}

extension FerryDeviceID: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
