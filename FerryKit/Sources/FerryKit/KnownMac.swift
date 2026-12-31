import Foundation
import Network

/// What this device remembers about a Mac it paired with, besides the key.
public struct RememberedMac: Equatable, Sendable {
    public var name: String
    /// Nil until the Mac has been seen advertising one.
    public var installID: UUID?

    public init(name: String, installID: UUID? = nil) {
        self.name = name
        self.installID = installID
    }
}

/// One row of the Mac list: a Mac on the network, or a paired one that is not there now.
public struct KnownMac: Identifiable, Hashable, Sendable {
    public let id: FerryDeviceID
    public let name: String
    public let isPaired: Bool
    /// Nil while the Mac is not advertising.
    public let discovered: DiscoveredMac?
    /// The paired identity this Mac had before someone chose Reset Pairing on it.
    public let replaces: FerryDeviceID?

    /// Where to try. A Mac that is away is asked for by its Bonjour name.
    public var target: DiscoveredMac {
        discovered ?? DiscoveredMac(
            deviceID: id,
            name: name,
            endpoint: .service(name: name, type: FerryService.type, domain: "local.", interface: nil)
        )
    }

    /// Macs on the network first, in the order given, then the paired ones that are away, by name.
    ///
    /// A Mac whose pairing was reset has a new id and the same install id. It takes the place of its old row.
    /// A shared name is not enough for that, because two Macs can have one.
    public static func list(
        discovered: [DiscoveredMac],
        paired: Set<FerryDeviceID>,
        remembered: [FerryDeviceID: RememberedMac]
    ) -> [KnownMac] {
        var seen: Set<FerryDeviceID> = []
        let present = discovered.filter { seen.insert($0.id).inserted }
        let away = remembered.filter { paired.contains($0.key) && !seen.contains($0.key) }
        var replaced: Set<FerryDeviceID> = []
        var rows = present.map { mac in
            var previous: FerryDeviceID?
            if !paired.contains(mac.id), let installID = mac.installID {
                previous = away.first { $0.value.installID == installID }?.key
            }
            if let previous { replaced.insert(previous) }
            return KnownMac(
                id: mac.id,
                name: mac.name,
                isPaired: paired.contains(mac.id),
                discovered: mac,
                replaces: previous
            )
        }
        rows += away.filter { !replaced.contains($0.key) }
            .map { KnownMac(id: $0.key, name: $0.value.name, isPaired: true, discovered: nil, replaces: nil) }
            .sorted { ($0.name, $0.id.rawValue.uuidString) < ($1.name, $1.id.rawValue.uuidString) }
        return rows
    }
}
