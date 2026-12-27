import Foundation
import Network

/// Failures a caller can act on at the protocol boundary.
///
/// A missing document is not one of these. The peer reports that with ``FerryMessage/error(_:)``,
/// because this layer does not look documents up.
public enum FerryProtocolError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The peer went away, or this side cancelled the connection.
    case connectionClosed
    /// The connection could not be established or stayed up.
    case connectionFailed
    /// A frame, or the message about to be sent, is larger than ``FerryFrame/maximumPayloadBytes``.
    case frameTooLarge
    /// The payload is not a message this version understands.
    case malformedMessage
    /// Hello offered a protocol version this build does not speak.
    case unsupportedVersion(offered: UInt16)

    public var description: String {
        switch self {
        case .connectionClosed:
            "The connection closed."
        case .connectionFailed:
            "The connection failed."
        case .frameTooLarge:
            "The frame is larger than \(FerryFrame.maximumPayloadBytes) bytes."
        case .malformedMessage:
            "The payload is not a ferry message."
        case .unsupportedVersion(let offered):
            "Protocol version \(offered) is not supported."
        }
    }

    static func transport(_ error: NWError) -> FerryProtocolError {
        switch error {
        case .posix(let code):
            switch code {
            case .EMSGSIZE:
                return .frameTooLarge
            case .EBADMSG:
                return .malformedMessage
            case .ECANCELED, .ECONNRESET, .EPIPE, .ENOTCONN, .ECONNABORTED, .ESHUTDOWN:
                return .connectionClosed
            default:
                return .connectionFailed
            }
        case .dns, .tls, .wifiAware:
            return .connectionFailed
        @unknown default:
            return .connectionFailed
        }
    }
}
