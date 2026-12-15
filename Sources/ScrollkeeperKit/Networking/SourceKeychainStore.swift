import Foundation
import Security
import TablesideAccounts

extension Credentials {
    /// An application key (DriveThruRPG's way of signing in), kept as the password of a fixed account name,
    /// without the spaces a paste brings around it.
    public static func applicationKey(_ key: String) -> Credentials {
        Credentials(email: applicationKeyAccount, password: key.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// True for credentials made by `applicationKey(_:)`.
    public var isApplicationKey: Bool { email == Self.applicationKeyAccount }

    static let applicationKeyAccount = "application-key"
}

public struct SourceKeychainError: Error, Equatable, LocalizedError {
    public let operation: String
    public let status: OSStatus

    public var errorDescription: String? {
        let detail = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
        return "\(operation) failed: \(detail)"
    }
}

/// Keeps a store's account as one internet-password item in the user's Keychain, filed under the store's server.
/// Scrollkeeper keeps its own items (the kit's `KeychainCredentialStore` syncs them through iCloud Keychain):
/// the items stay where earlier versions saved them.
public struct SourceKeychainStore: CredentialStore {
    private let server: String
    /// What the item holds, for error messages: "the Paizo password".
    private let secret: String

    /// The item of `source`, filed under its Keychain server.
    public init(source: LibrarySource = .paizo) {
        server = source.keychainServer
        secret = "the \(source.label) \(source.secretName)"
    }

    /// An item filed under any server. Used by tests, which keep away from the real items.
    public init(server: String) {
        self.server = server
        secret = "the password"
    }

    public func load() -> Credentials? {
        var query = baseQuery
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnAttributes as String] = true
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let item = result as? [String: Any],
              let email = item[kSecAttrAccount as String] as? String,
              let data = item[kSecValueData as String] as? Data,
              let password = String(data: data, encoding: .utf8)
        else { return nil }
        return Credentials(email: email, password: password)
    }

    public func save(_ credentials: Credentials) throws {
        try delete()
        var attributes = baseQuery
        attributes[kSecAttrAccount as String] = credentials.email
        attributes[kSecValueData as String] = Data(credentials.password.utf8)
        attributes[kSecAttrLabel as String] = "Scrollkeeper (\(server))"
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw SourceKeychainError(operation: "Saving \(secret) to the Keychain", status: status)
        }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SourceKeychainError(operation: "Removing \(secret) from the Keychain", status: status)
        }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassInternetPassword,
            kSecAttrServer as String: server,
            kSecAttrProtocol as String: kSecAttrProtocolHTTPS
        ]
    }
}
