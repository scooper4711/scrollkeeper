import CryptoKit
import Foundation

/// Whose account each store's list came from, by store key, so that a list kept at Sign Out is never taken for another
/// account's (#185). Kept in `libraryOwners.json`, the same in Scrollkeeper for Android.
public struct LibraryOwners: Sendable {
    /// The owner of a list that no account may take for its own.
    public static let nobody = ""

    public static let fileName = "libraryOwners.json"

    private var file: URL
    private var owners: [String: String]

    /// Reads the stored owners. A file that can't be read counts as missing.
    public init(directory: URL) {
        file = directory.appending(path: Self.fileName)
        let stored = try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))
        owners = stored ?? [:]
    }

    /// The owner an account's email address gives: a hash, so the file doesn't hold the address.
    public static func owner(email: String) -> String {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return SHA256.hash(data: Data(normalized.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The owner of the store's list, or nil when none was ever written.
    public func owner(of store: String) -> String? { owners[store] }

    /// False when the store's list is another account's than `account`. Without an account there is nobody to keep
    /// it from, and a list without an owner is the account's.
    public func isList(of store: String, usableBy account: String?) -> Bool {
        guard let account, let owner = owners[store] else { return true }
        return owner == account
    }

    /// Gives a list without an owner one, before the account changes: the signed-in account, or nobody.
    public mutating func markList(of store: String, signedIn account: String?) throws {
        guard owners[store] == nil else { return }
        try setOwner(account ?? Self.nobody, of: store)
    }

    /// Writes the owner to the disk. Throws, with the owner as it was, when that fails.
    public mutating func setOwner(_ owner: String, of store: String) throws {
        var changed = owners
        changed[store] = owner
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(changed)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: file, options: .atomic)
        owners = changed
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        // A backup with it does no harm: the next launch compares it with the account again.
        try? file.setResourceValues(values)
    }

    #if os(macOS)
    private static let restart = "quit Scrollkeeper and open it again."
    #else
    private static let restart = "close Scrollkeeper and open it again."
    #endif

    /// What the user reads when another account has signed in but the list before can't be replaced.
    public static let listNotReplaced = "Loading your library failed: the list of the account before can't be "
        + "replaced on this device. Check that there is free space, then " + restart
}
