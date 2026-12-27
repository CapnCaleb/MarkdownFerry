import Foundation

/// Encodes one message as a UTF-8 JSON payload, and decodes one payload back.
///
/// Dates travel as integer Unix milliseconds. Object keys are sorted so the bytes
/// do not depend on the order fields were written.
public enum FerryMessageCodec {
    public static func encode(_ message: FerryMessage) throws(FerryProtocolError) -> Data {
        let payload: Data
        do {
            payload = try encoder().encode(message)
        } catch {
            throw .malformedMessage
        }
        guard payload.count <= FerryFrame.maximumPayloadBytes else {
            throw .frameTooLarge
        }
        return payload
    }

    public static func decode(_ payload: Data) throws(FerryProtocolError) -> FerryMessage {
        guard payload.count <= FerryFrame.maximumPayloadBytes else {
            throw .frameTooLarge
        }
        do {
            return try decoder().decode(FerryMessage.self, from: payload)
        } catch {
            throw .malformedMessage
        }
    }

    private static let millisecondsPerSecond = 1000.0

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            let milliseconds = date.timeIntervalSince1970 * millisecondsPerSecond
            guard milliseconds.isFinite, let encoded = Int64(exactly: milliseconds.rounded(.toNearestOrAwayFromZero)) else {
                throw EncodingError.invalidValue(
                    date,
                    .init(codingPath: encoder.codingPath, debugDescription: "The modification date cannot be encoded.")
                )
            }
            try container.encode(encoded)
        }
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let milliseconds = try container.decode(Int64.self)
            return Date(timeIntervalSince1970: Double(milliseconds) / millisecondsPerSecond)
        }
        return decoder
    }
}
