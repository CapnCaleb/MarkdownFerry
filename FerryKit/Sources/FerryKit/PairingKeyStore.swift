import Foundation
import Security

/// Failures from the pairing keychain. A missing item is an empty read, not an error.
public enum PairingKeyStoreError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The keychain refused the request. The status is the Security framework result.
    case failed(OSStatus)

    public var description: String {
        switch self {
        case .failed(let status):
            "The pairing keychain failed (\(status))."
        }
    }
}

/// Stores the local device id and one long-term key per paired peer.
///
/// Shipping code uses ``KeychainPairingKeyStore``. Tests pass their own store.
/// This type does not know what a passcode is.
public protocol PairingKeyStore: Sendable {
    func data(for account: String) throws(PairingKeyStoreError) -> Data?
    func set(_ data: Data, for account: String) throws(PairingKeyStoreError)
    func remove(_ account: String) throws(PairingKeyStoreError)
    func accounts() throws(PairingKeyStoreError) -> [String]
}

/// Generic-password keychain items for pairing, kept on this device only.
///
/// Items use `kSecClassGenericPassword` and `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
/// in the data-protection keychain. They are not synchronized. Each app has its own
/// keychain; the two apps do not share items.
public final class KeychainPairingKeyStore: PairingKeyStore, Sendable {
    /// Service name shared by every pairing item this process writes.
    public static let service = "com.caleb.markdownferry.pairing"

    public init() {}

    public func data(for account: String) throws(PairingKeyStoreError) -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw .failed(status)
        }
        return data
    }

    public func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        var query = baseQuery(account: account)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let update = [kSecValueData as String: data] as CFDictionary
            let updated = SecItemUpdate(baseQuery(account: account) as CFDictionary, update)
            guard updated == errSecSuccess else {
                throw .failed(updated)
            }
            return
        }
        guard status == errSecSuccess else {
            throw .failed(status)
        }
    }

    public func remove(_ account: String) throws(PairingKeyStoreError) {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw .failed(status)
        }
    }

    public func accounts() throws(PairingKeyStoreError) -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecReturnAttributes as String: true,
            kSecUseDataProtectionKeychain as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return []
        }
        guard status == errSecSuccess else {
            throw .failed(status)
        }
        guard let items = result as? [[String: Any]] else {
            throw .failed(errSecInternalError)
        }
        return items.compactMap { $0[kSecAttrAccount as String] as? String }
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }
}
