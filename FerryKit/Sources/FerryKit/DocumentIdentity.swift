import CryptoKit
import Foundation

/// Stable identity of one vended document.
///
/// The server mints this once, when the document starts being vended. It does not change
/// when the file's contents change. ``ContentHash`` is the version.
public struct DocumentID: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: UUID

    public init() {
        rawValue = UUID()
    }

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue.uuidString }
}

extension DocumentID: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// SHA-256 of a document's UTF-8 Markdown. This is the document's version.
public struct ContentHash: Hashable, Sendable, CustomStringConvertible {
    public static let byteCount = 32

    public let bytes: Data

    public init(of markdown: String) {
        bytes = Data(SHA256.hash(data: Data(markdown.utf8)))
    }

    public var hex: String {
        Self.hex(from: bytes)
    }

    public var description: String { hex }

    private init(bytes: Data) {
        precondition(bytes.count == Self.byteCount)
        self.bytes = bytes
    }

    private static let hexDigits = Array("0123456789abcdef".utf8)
    private static let hexCharacterCount = byteCount * 2

    private static func hex(from bytes: Data) -> String {
        var encoded = [UInt8]()
        encoded.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            encoded.append(hexDigits[Int(byte >> 4)])
            encoded.append(hexDigits[Int(byte & 0x0F)])
        }
        return String(decoding: encoded, as: UTF8.self)
    }

    private static func data(hex: String) -> Data? {
        guard hex.count == hexCharacterCount else { return nil }
        var bytes = Data()
        bytes.reserveCapacity(byteCount)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        guard bytes.count == byteCount else { return nil }
        return bytes
    }
}

extension ContentHash: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let hex = try container.decode(String.self)
        guard let bytes = Self.data(hex: hex) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "A content hash is \(Self.hexCharacterCount) hexadecimal characters."
            )
        }
        self.init(bytes: bytes)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(hex)
    }
}
