import Foundation
import TablesideShared
import TablesideAccounts

/// The outside world the store depends on. Tests supply stubs and temporary directories.
public struct LibraryEnvironment: Sendable {
    public var http: HTTPClient
    /// Makes a client with no cookies of `http`'s, for a sign-in checked on its own; nil checks through `http`,
    /// which is right for clients that keep no cookies (tests, the demo).
    public var makeCheckingHTTP: (@Sendable () -> HTTPClient)?
    /// Where each source's account is kept. Every source has one; those not signed in to are empty.
    public var credentialStores: [LibrarySource: CredentialStore]
    /// Holds the catalog, metadata and tags.
    public var dataDirectory: URL
    /// Where downloaded files go unless the user chooses another folder.
    public var defaultDownloadDirectory: URL
    /// Cover artwork, one image per SKU.
    public var coversDirectory: URL
    /// Scrollkeeper's folder in the Tableside Toolkit's App Group (`ToolkitGroup.scrollkeeperFolder()`), where the
    /// other toolkit apps find its downloads, covers and library list; nil outside the group, and in demo mode.
    public var toolkitFolder: URL?
    public var settings: SettingsStore
    /// How much the app asks Paizo about updated files.
    public var updateCheckPolicy = UpdateCheckPolicy.standard
    /// The current time. Tests supply their own.
    public var now: @Sendable () -> Date = { Date() }
    /// The free titles added to every library; the app adds `BuiltInTitles.all`.
    public var builtInTitles: [BuiltInTitle] = []
    /// True for the demo library (`demo()`), whose data is thrown away when it ends.
    public var isDemo = false

    /// An environment whose Paizo account lives in `credentials`; every other source's starts empty, in memory.
    public init(
        http: HTTPClient,
        credentials: CredentialStore,
        dataDirectory: URL,
        settings: SettingsStore
    ) {
        self.http = http
        var stores: [LibrarySource: CredentialStore] = [:]
        for source in LibrarySource.allCases {
            stores[source] = source == .paizo ? credentials : InMemoryCredentialStore()
        }
        credentialStores = stores
        self.dataDirectory = dataDirectory
        defaultDownloadDirectory = dataDirectory.appending(path: "Files", directoryHint: .isDirectory)
        coversDirectory = dataDirectory.appending(path: "Covers", directoryHint: .isDirectory)
        self.settings = settings
    }

    /// The Paizo account's store.
    public var credentials: CredentialStore { credentials(for: .paizo) }

    /// Where the account of `source` is kept.
    public func credentials(for source: LibrarySource) -> CredentialStore {
        // Every source gets a store in `init`; the fallback only keeps this total.
        credentialStores[source] ?? InMemoryCredentialStore()
    }

    /// The real thing: URLSession, the Keychain and the app's own folders.
    ///
    /// Downloads and covers go into the toolkit folder the Tableside Toolkit apps share, unless the user chooses
    /// another place for downloads (Mac only). A build outside the App Group keeps them where they were before: in
    /// the data folder on a Mac, in the app's Documents folder on an iPad.
    public static func live() -> LibraryEnvironment {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        var environment = LibraryEnvironment(
            http: URLSessionHTTPClient(),
            credentials: SourceKeychainStore(source: .paizo),
            dataDirectory: support.appending(path: "Scrollkeeper", directoryHint: .isDirectory),
            settings: SettingsStore(suiteName: "")
        )
        for source in LibrarySource.allCases {
            environment.credentialStores[source] = SourceKeychainStore(source: source)
        }
        environment.makeCheckingHTTP = { URLSessionHTTPClient() }
        environment.builtInTitles = BuiltInTitles.all
        #if os(iOS)
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            environment.defaultDownloadDirectory = documents
        }
        #endif
        if let toolkit = ToolkitGroup.scrollkeeperFolder() {
            DemoSharing.removeDemo(from: toolkit)
            environment.useToolkitFolder(toolkit)
        }
        return environment
    }

    /// Shares the demo's downloads, covers and library list through `folder` when no real library is there
    /// (library-manager 13.7).
    mutating func useDemoToolkitFolder(_ folder: URL) {
        guard DemoSharing.canShare(in: folder), (try? DemoSharing.claim(folder)) != nil else { return }
        toolkitFolder = folder
        defaultDownloadDirectory = folder.appending(path: "Files", directoryHint: .isDirectory)
        coversDirectory = folder.appending(path: "Covers", directoryHint: .isDirectory)
    }

    /// Keeps the downloads and covers in `folder` from now on, moving those in the old default folders there the
    /// first time.
    mutating func useToolkitFolder(_ folder: URL) {
        let move = FolderMove()
        toolkitFolder = folder
        defaultDownloadDirectory = move.destination(
            legacy: defaultDownloadDirectory, shared: folder.appending(path: "Files", directoryHint: .isDirectory)
        )
        coversDirectory = move.destination(
            legacy: coversDirectory, shared: folder.appending(path: "Covers", directoryHint: .isDirectory)
        )
    }
}

extension LibraryEnvironment {
    /// The launch argument that starts the app in demo mode.
    public static let demoArgument = "-ScrollkeeperDemo"

    /// The launch argument followed by how many seconds each demo download takes. The UI tests ask for long ones,
    /// so that a download is still running when a slow simulator gets around to looking.
    public static let demoDownloadSecondsArgument = "-demoDownloadSeconds"

    public static let defaultDemoDownloadDuration: TimeInterval = 8

    /// The environment the app should run in: demo mode when launched with `demoArgument`.
    public static func forLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> LibraryEnvironment {
        guard arguments.contains(demoArgument) else { return live() }
        return demo(downloadDuration: demoDownloadDuration(in: arguments))
    }

    /// The seconds given after `demoDownloadSecondsArgument`, or the usual eight without a usable number.
    static func demoDownloadDuration(in arguments: [String]) -> TimeInterval {
        guard let name = arguments.firstIndex(of: demoDownloadSecondsArgument),
              arguments.indices.contains(name + 1),
              let seconds = TimeInterval(arguments[name + 1]), seconds > 0
        else { return defaultDemoDownloadDuration }
        return seconds
    }

    /// An invented library served from inside the app, already signed in, kept in a temporary folder that starts
    /// empty on every launch. Only the free titles' downloads reach the network, and nothing the Keychain. On the Mac
    /// it shares through the App Group when no real library is there (library-manager 13.7).
    public static func demo(downloadDuration: TimeInterval = defaultDemoDownloadDuration,
                            outside: HTTPClient = URLSessionHTTPClient()) -> LibraryEnvironment {
        let run = UUID().uuidString
        var environment = LibraryEnvironment(
            http: DemoHTTPClient(downloadDuration: downloadDuration, outside: outside),
            credentials: InMemoryCredentialStore(Credentials(email: "demo@example.com", password: "demo")),
            dataDirectory: FileManager.default.temporaryDirectory.appending(path: "ScrollkeeperDemo-" + run),
            settings: SettingsStore(suiteName: "ScrollkeeperDemo-" + run)
        )
        environment.isDemo = true
        // Signed in to the demo's DriveThruRPG part too, so the demo shows a title bought from both stores.
        environment.credentialStores[.driveThruRPG] = InMemoryCredentialStore(.applicationKey(DemoDriveThru.key))
        // The free titles every library has, downloaded from Paizo as in a real one (13.6).
        environment.builtInTitles = BuiltInTitles.all
        // Not on an iPad, where the UI tests need each demo launch to start with nothing downloaded.
        #if os(macOS)
        if let toolkit = ToolkitGroup.scrollkeeperFolder() {
            environment.useDemoToolkitFolder(toolkit)
        }
        #endif
        return environment
    }
}

/// User settings kept in user defaults.
public struct SettingsStore: Sendable {
    private let suiteName: String

    /// An empty suite name means the app's standard defaults.
    public init(suiteName: String) {
        self.suiteName = suiteName
    }

    /// The folder the user chose for downloads, or an empty string for the default.
    public var downloadDirectoryPath: String {
        get { defaults.string(forKey: Self.downloadDirectoryKey) ?? "" }
        nonmutating set { defaults.set(newValue, forKey: Self.downloadDirectoryKey) }
    }

    /// A bookmark of the folder the user chose for downloads, which reaches it from inside the App Sandbox.
    /// Nil for the default folder, and for a folder chosen before bookmarks were kept.
    public var downloadDirectoryBookmark: Data? {
        get { defaults.data(forKey: Self.downloadDirectoryBookmarkKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.downloadDirectoryBookmarkKey) }
    }

    /// Whether Paizo's library has been listed to the end (`hasCompletedFullSync(for:)`).
    public var hasCompletedFullSync: Bool {
        get { hasCompletedFullSync(for: .paizo) }
        nonmutating set { defaults.set(newValue, forKey: Self.completedFullSyncKey(for: .paizo)) }
    }

    /// False until a full sync of the source has run to the end, so an interrupted first sync is started again.
    public func hasCompletedFullSync(for source: LibrarySource) -> Bool {
        defaults.bool(forKey: Self.completedFullSyncKey(for: source))
    }

    public func markFullSyncCompleted(for source: LibrarySource) {
        defaults.set(true, forKey: Self.completedFullSyncKey(for: source))
    }

    /// Makes the next sign-in to the source start with a full sync.
    public func forgetFullSync(for source: LibrarySource) {
        defaults.removeObject(forKey: Self.completedFullSyncKey(for: source))
    }

    /// The `ProductMetadata.schemaVersion` the stored metadata was fetched with.
    public var metadataVersion: Int {
        get { defaults.integer(forKey: Self.metadataVersionKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.metadataVersionKey) }
    }

    /// Whether the app looks for a newer version when it opens. On until the user turns it off.
    public var checksForUpdatesAtLaunch: Bool {
        get { defaults.object(forKey: Self.updateCheckAtLaunchKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.updateCheckAtLaunchKey) }
    }

    private var defaults: UserDefaults {
        (suiteName.isEmpty ? nil : UserDefaults(suiteName: suiteName)) ?? .standard
    }

    /// The key of `checksForUpdatesAtLaunch`, for views that bind a switch to it.
    public static let updateCheckAtLaunchKey = "checksForUpdatesAtLaunch"
    private static let downloadDirectoryKey = "downloadDirectoryPath"
    private static let downloadDirectoryBookmarkKey = "downloadDirectoryBookmark"
    /// Paizo keeps the key it had before there were other sources, so nothing syncs again after an upgrade.
    private static func completedFullSyncKey(for source: LibrarySource) -> String {
        source == .paizo ? "hasCompletedFullSync" : "hasCompletedFullSync-" + source.rawValue
    }
    private static let metadataVersionKey = "metadataVersion"
}
