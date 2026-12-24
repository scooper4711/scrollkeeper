import Foundation

/// Where settings are kept: the app's user defaults, or memory for the demo and the tests.
public protocol SettingsStorage: Sendable {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
}

extension UserDefaults: SettingsStorage {}

/// Keeps settings in memory only, so a demo launch or a test leaves no file in `~/Library/Preferences`.
/// `@unchecked Sendable`: the values are guarded by `lock`.
public final class InMemorySettingsStorage: SettingsStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    public init() {}

    public func object(forKey key: String) -> Any? { lock.withLock { values[key] } }

    public func set(_ value: Any?, forKey key: String) {
        lock.withLock { values[key] = value }
    }

    public func removeObject(forKey key: String) {
        lock.withLock { _ = values.removeValue(forKey: key) }
    }
}

/// User settings: kept in the app's user defaults (`standard`), or in memory (`inMemory()`).
public struct SettingsStore: Sendable {
    private let defaults: any SettingsStorage

    public init(storage: any SettingsStorage) {
        defaults = storage
    }

    /// The app's own settings, in its standard user defaults.
    public static var standard: SettingsStore { SettingsStore(storage: UserDefaults.standard) }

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

    /// Whether the source has refused the kept password: `paizoRefusedSignIn` for Paizo.
    public func refusedSignIn(to source: LibrarySource) -> RefusedSignIn {
        RefusedSignIn(storage: defaults, key: source.rawValue + "RefusedSignIn")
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
    private static let metadataVersionKey = "metadataVersion"
}
