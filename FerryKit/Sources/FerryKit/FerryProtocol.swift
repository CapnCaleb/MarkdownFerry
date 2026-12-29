/// The protocol version this build speaks.
public enum FerryProtocol: Sendable {
    /// Hello carries this value. A peer that offers anything else is refused.
    ///
    /// Version 2 added ``FerryMessage/review(_:)`` and ``FerryMessage/reviewReceived(id:)``.
    /// Version 3 added ``DocumentListing/origin``, and a changed notice carries the whole listing.
    public static let version: UInt16 = 3

    /// Accepts a hello version this build can speak.
    public static func accept(version offered: UInt16) throws(FerryProtocolError) {
        guard offered == version else {
            throw FerryProtocolError.unsupportedVersion(offered: offered)
        }
    }
}
