import Foundation

/// Length-prefix framing for one ferry message.
///
/// A frame is a fixed-size big-endian length, then that many payload bytes.
/// The length does not include itself. ``maximumPayloadBytes`` is the only frame-size limit;
/// the framer and the encoder both refuse anything larger so a peer cannot force an unbounded buffer.
public enum FerryFrame {
    /// Bytes in the big-endian length header. The header is a `UInt32`.
    public static let headerByteCount = MemoryLayout<UInt32>.size

    /// Largest payload this protocol will send or accept.
    ///
    /// 8 MiB covers a very long Markdown document plus its JSON envelope, and it is small enough
    /// that one frame cannot pin an arbitrary allocation. The cap is on the encoded payload,
    /// so the Markdown text itself has to fit under this once it is wrapped in a message.
    public static let maximumPayloadBytes = 8 * 1024 * 1024

    static func header(payloadLength: Int) throws(FerryProtocolError) -> Data {
        guard payloadLength >= 0, payloadLength <= maximumPayloadBytes else {
            throw .frameTooLarge
        }
        var raw = UInt32(payloadLength).bigEndian
        return withUnsafeBytes(of: &raw) { Data($0) }
    }

    static func payloadLength(in buffer: UnsafeRawBufferPointer) -> Int? {
        guard buffer.count >= headerByteCount else { return nil }
        var raw = UInt32.zero
        withUnsafeMutableBytes(of: &raw) { destination in
            destination.copyBytes(from: UnsafeRawBufferPointer(rebasing: buffer.prefix(headerByteCount)))
        }
        return Int(UInt32(bigEndian: raw))
    }
}
