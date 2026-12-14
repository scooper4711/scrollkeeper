import Foundation

/// A store whose library Scrollkeeper keeps. Every entitlement comes from exactly one.
public enum LibrarySource: String, Codable, CaseIterable, Sendable {
    case paizo
    case driveThruRPG

    /// The store's name as the user knows it.
    public var label: String {
        switch self {
        case .paizo: "Paizo"
        case .driveThruRPG: "DriveThruRPG"
        }
    }

    /// The server the store's Keychain item is filed under.
    public var keychainServer: String {
        switch self {
        case .paizo: "store.paizo.com"
        case .driveThruRPG: "api.drivethrurpg.com"
        }
    }

    /// What the user signs in with, for messages about the stored secret.
    public var secretName: String {
        switch self {
        case .paizo: "password"
        case .driveThruRPG: "application key"
        }
    }

    /// Decodes a stored value, taking an unknown one (written by a newer version) as Paizo's.
    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = LibrarySource(rawValue: value) ?? .paizo
    }
}
