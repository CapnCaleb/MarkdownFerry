/// The protocol version this build speaks.
public enum FerryProtocol: Sendable {
    /// Hello carries this value. A peer that offers anything else is refused.
    ///
    /// Version 2 added ``FerryMessage/review(_:)`` and ``FerryMessage/reviewReceived(id:)``.
    public static let version: UInt16 = 2

    /// Accepts a hello version this build can speak.
    public static func accept(version offered: UInt16) throws(FerryProtocolError) {
        guard offered == version else {
            throw FerryProtocolError.unsupportedVersion(offered: offered)
        }
    }
}
