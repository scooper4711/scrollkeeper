import Foundation
import Security

public struct Credentials: Sendable, Equatable {
    public var email: String
    public var password: String

    public init(email: String, password: String) {
        self.email = email
        self.password = password
    }

    /// An application key (DriveThruRPG's way of signing in), kept as the password of a fixed account name.
    public static func applicationKey(_ key: String) -> Credentials {
        Credentials(email: applicationKeyAccount, password: key)
    }

    /// True for credentials made by `applicationKey(_:)`.
    public var isApplicationKey: Bool { email == Self.applicationKeyAccount }

    public var isComplete: Bool { !email.isEmpty && !password.isEmpty }

    static let applicationKeyAccount = "application-key"
}

/// Where a store's account is kept between launches.
public protocol CredentialStore: Sendable {
    func load() -> Credentials?
    func save(_ credentials: Credentials) throws
    func delete() throws
}

/// Keeps the account in memory only. Used by demo mode and by tests.
/// `@unchecked Sendable`: the account is guarded by `lock`.
public final class InMemoryCredentialStore: CredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Credentials?

    public init(_ credentials: Credentials? = nil) {
        stored = credentials
    }

    public func load() -> Credentials? { lock.withLock { stored } }

    public func save(_ credentials: Credentials) throws { lock.withLock { stored = credentials } }

    public func delete() throws { lock.withLock { stored = nil } }
}

public struct KeychainError: Error, Equatable, LocalizedError {
    public let operation: String
    public let status: OSStatus

    public var errorDescription: String? {
        let detail = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
        return "\(operation) failed: \(detail)"
    }
}

/// Keeps the account as one internet-password item in the user's Keychain.
public struct KeychainCredentialStore: CredentialStore {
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
            throw KeychainError(operation: "Saving \(secret) to the Keychain", status: status)
        }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(operation: "Removing \(secret) from the Keychain", status: status)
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
