import Foundation
import TablesideAccounts
import TablesideShared

/// User settings: kept in the app's user defaults (`standard`), or in memory (`inMemory()`).
public struct SettingsStore: Sendable {
    private let defaults: any SettingsStorage

    public init(storage: any SettingsStorage) {
        defaults = storage
    }

    /// The app's own settings, in its standard user defaults.
    public static var standard: SettingsStore { SettingsStore(storage: UserDefaultsStorage.standard) }

    /// Settings that last only as long as this value and its copies: for the demo and the tests.
    public static func inMemory() -> SettingsStore { SettingsStore(storage: InMemorySettingsStorage()) }

    /// The folder the user chose for downloads, or an empty string for the default.
    public var downloadDirectoryPath: String {
        get { defaults.object(forKey: Self.downloadDirectoryKey) as? String ?? "" }
        nonmutating set { defaults.set(newValue, forKey: Self.downloadDirectoryKey) }
    }

    /// A bookmark of the folder the user chose for downloads, which reaches it from inside the App Sandbox.
    /// Nil for the default folder, and for a folder chosen before bookmarks were kept.
    public var downloadDirectoryBookmark: Data? {
        get { defaults.object(forKey: Self.downloadDirectoryBookmarkKey) as? Data }
        nonmutating set { defaults.set(newValue, forKey: Self.downloadDirectoryBookmarkKey) }
    }

    /// Whether the source's library is known to the end: false until a full sync has finished, and again from a
    /// refresh's first new title until its end (#177). The next sync, or the next launch, then lists it in full.
    public func hasCompletedFullSync(for source: LibrarySource) -> Bool {
        defaults.object(forKey: Self.completedFullSyncKey(for: source)) as? Bool ?? false
    }

    public func markFullSyncCompleted(for source: LibrarySource) {
        defaults.set(true, forKey: Self.completedFullSyncKey(for: source))
    }

    /// Makes the source's next sync a full one, at sign-in, at launch or when the user asks for new titles.
    public func forgetFullSync(for source: LibrarySource) {
        defaults.removeObject(forKey: Self.completedFullSyncKey(for: source))
    }

    /// Remembers that the source has refused the kept password: `paizoRefusedSignIn` for Paizo (#189).
    public func signInRefusals(by source: LibrarySource) -> SignInRefusals {
        SignInRefusals(storage: defaults, key: source.rawValue + "RefusedSignIn")
    }

    /// Whether the user hasn't read yet that an earlier account's downloads are still there (#185).
    public var tellsOfFormerFiles: Bool {
        get { defaults.object(forKey: Self.tellsOfFormerFilesKey) as? Bool ?? false }
        nonmutating set { defaults.set(newValue, forKey: Self.tellsOfFormerFilesKey) }
    }

    /// The `ProductMetadata.schemaVersion` the stored metadata was fetched with.
    public var metadataVersion: Int {
        get { defaults.object(forKey: Self.metadataVersionKey) as? Int ?? 0 }
        nonmutating set { defaults.set(newValue, forKey: Self.metadataVersionKey) }
    }

    private static let downloadDirectoryKey = "downloadDirectoryPath"
    private static let downloadDirectoryBookmarkKey = "downloadDirectoryBookmark"
    /// Paizo keeps the key it had before there were other sources, so nothing syncs again after an upgrade.
    private static func completedFullSyncKey(for source: LibrarySource) -> String {
        source == .paizo ? "hasCompletedFullSync" : "hasCompletedFullSync-" + source.rawValue
    }
    private static let tellsOfFormerFilesKey = "tellsOfFormerFiles"
    private static let metadataVersionKey = "metadataVersion"
}
