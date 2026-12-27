import Foundation
import Network

/// Bonjour service the Mac advertises and the viewer browses.
///
/// The type is `_mdferry._tcp`. The instance name is the Mac's name, trimmed to a single
/// DNS label. The TXT record carries this Mac's device id so a viewer can tell a paired
/// Mac from a new one without opening a connection.
public enum FerryService {
    /// Bonjour service type, including the transport.
    public static let type = "_mdferry._tcp"

    /// TXT key whose value is the Mac's ``FerryDeviceID`` UUID string.
    public static let deviceIDKey = "id"

    /// Longest Bonjour instance name, in UTF-8 bytes. A DNS label is 63 bytes.
    public static let maximumNameUTF8Bytes = 63

    /// Name used when the Mac has no sharing name.
    public static let fallbackName = "Mac"

    /// TXT record a listener should publish for `deviceID`.
    public static func record(deviceID: FerryDeviceID) -> NWTXTRecord {
        NWTXTRecord([deviceIDKey: deviceID.rawValue.uuidString])
    }

    /// Reads the device id from a discovered TXT record.
    public static func deviceID(in record: NWTXTRecord) -> FerryDeviceID? {
        guard let value = record[deviceIDKey], let uuid = UUID(uuidString: value) else {
            return nil
        }
        return FerryDeviceID(rawValue: uuid)
    }

    /// Trims `name` to one Bonjour label without splitting a UTF-8 character.
    ///
    /// An empty or blank name becomes ``fallbackName``.
    public static func fitting(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? fallbackName : trimmed
        var result = ""
        var used = 0
        for character in base {
            let bytes = Data(String(character).utf8).count
            if used + bytes > maximumNameUTF8Bytes {
                break
            }
            result.append(character)
            used += bytes
        }
        return result.isEmpty ? fallbackName : result
    }
}
