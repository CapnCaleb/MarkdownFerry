import Foundation
import Synchronization
@testable import FerryKit

/// Pairing store that keeps items in memory. The shipping keychain is not used here.
final class MemoryPairingKeyStore: PairingKeyStore, Sendable {
    private let values = Mutex<[String: Data]>([:])

    func data(for account: String) throws(PairingKeyStoreError) -> Data? {
        values.withLock { $0[account] }
    }

    func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        values.withLock { stored in
            stored[account] = data
        }
    }

    func remove(_ account: String) throws(PairingKeyStoreError) {
        values.withLock { stored in
            _ = stored.removeValue(forKey: account)
        }
    }

    func accounts() throws(PairingKeyStoreError) -> [String] {
        values.withLock { Array($0.keys) }
    }
}
