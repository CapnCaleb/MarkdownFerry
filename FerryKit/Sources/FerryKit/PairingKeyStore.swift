import Foundation
import OSLog
import Security

/// Failures from the pairing keychain. A missing item is an empty read, not an error.
public enum PairingKeyStoreError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The keychain refused the request. The status is the Security framework result.
    case failed(OSStatus)

    /// Whether a person refused: Deny or a dismissed question, a cancelled unlock, or a wrong keychain password.
    public var isDenied: Bool {
        switch self {
        case .failed(let status):
            [errSecUserCanceled, errSecAuthFailed, errSecNoAccessForItem].contains(status)
        }
    }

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

/// Generic-password keychain items for pairing. They are never synchronized.
///
/// iOS uses the data-protection keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
/// macOS uses the login keychain. The data-protection keychain there refuses an app without a
/// provisioning profile (`errSecMissingEntitlement`). See docs/decisions/0021.
///
/// A refused request logs its operation and status, never an account or a key.
public final class KeychainPairingKeyStore: PairingKeyStore, Sendable {
    /// Service name shared by every pairing item this process writes.
    public static let service = "com.caleb.markdownferry.pairing"

    #if os(macOS)
    static let usesDataProtectionKeychain = false
    #else
    static let usesDataProtectionKeychain = true
    #endif

    private static let log = Logger(subsystem: "com.caleb.markdownferry", category: "keychain")

    private let service: String

    public convenience init() {
        self.init(service: Self.service)
    }

    /// Tests pass their own service, so they never touch this Mac's pairings.
    init(service: String) {
        self.service = service
    }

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
            throw Self.failure(status, "read")
        }
        return data
    }

    public func set(_ data: Data, for account: String) throws(PairingKeyStoreError) {
        var query = baseQuery(account: account)
        query[kSecValueData as String] = data
        #if !os(macOS)
        // The login keychain has no accessibility classes.
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        #endif
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let update = [kSecValueData as String: data] as CFDictionary
            let updated = SecItemUpdate(baseQuery(account: account) as CFDictionary, update)
            guard updated == errSecSuccess else {
                throw Self.failure(updated, "update")
            }
            return
        }
        guard status == errSecSuccess else {
            throw Self.failure(status, "add")
        }
    }

    public func remove(_ account: String) throws(PairingKeyStoreError) {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw Self.failure(status, "delete")
        }
    }

    public func accounts() throws(PairingKeyStoreError) -> [String] {
        var query = baseQuery()
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        query[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return []
        }
        guard status == errSecSuccess else {
            throw Self.failure(status, "list")
        }
        guard let items = result as? [[String: Any]] else {
            throw Self.failure(errSecInternalError, "list")
        }
        return items.compactMap { $0[kSecAttrAccount as String] as? String }
    }

    private func baseQuery(account: String) -> [String: Any] {
        var query = baseQuery()
        query[kSecAttrAccount as String] = account
        return query
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecUseDataProtectionKeychain as String: Self.usesDataProtectionKeychain,
        ]
    }

    private static func failure(_ status: OSStatus, _ operation: String) -> PairingKeyStoreError {
        log.error("Pairing keychain \(operation, privacy: .public) failed: \(status, privacy: .public)")
        return .failed(status)
    }
}
