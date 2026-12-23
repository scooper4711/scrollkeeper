import Foundation

/// A store whose library Scrollkeeper keeps. Every entitlement comes from exactly one.
public enum LibrarySource: String, Codable, CaseIterable, Sendable {
    case paizo
    case driveThruRPG
    case myMiniFactory

    /// The store's name as the user knows it.
    public var label: String {
        switch self {
        case .paizo: "Paizo"
        case .driveThruRPG: "DriveThruRPG"
        case .myMiniFactory: "MyMiniFactory"
        }
    }

    /// The server the store's Keychain item is filed under.
    public var keychainServer: String {
        switch self {
        case .paizo: "store.paizo.com"
        case .driveThruRPG: "api.drivethrurpg.com"
        case .myMiniFactory: "www.myminifactory.com"
        }
    }

    /// What the user signs in with, for messages about the stored secret.
    public var secretName: String {
        switch self {
        case .paizo: "password"
        case .driveThruRPG: "application key"
        case .myMiniFactory: "sign-in"
        }
    }

    /// Decodes a stored value, taking an unknown one (written by a newer version) as Paizo's.
    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = LibrarySource(rawValue: value) ?? .paizo
    }
}

extension LibrarySource {
    /// The store a title key is from. DriveThruRPG sells Paizo's books too, and those have Paizo's keys.
    init(titleKey: String) {
        self = DriveThruProductInfo.isDriveThruKey(titleKey) ? .driveThruRPG
            : MyMiniFactoryMapping.isMyMiniFactoryKey(titleKey) ? .myMiniFactory : .paizo
    }

    /// True for a title key only a store other than Paizo knows (`dtrpg-…`, `mmf-…`): the Paizo store isn't asked
    /// about it, and only its own store describes it.
    public static func isStoreOnlyKey(_ key: String) -> Bool { LibrarySource(titleKey: key) != .paizo }
}
