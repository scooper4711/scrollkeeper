import Foundation
import ScrollkeeperFiles
import TablesideShared
import TablesideAccounts
import Observation

public struct ArtworkProgress: Equatable, Sendable {
    public var done = 0
    public var total = 0

    public var isRunning: Bool { done < total }
    public var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
}

/// The app's state: the catalog, what is visible, and everything in progress.
///
/// Views read these properties and call the methods; all logic stays here and in the types it uses.
@MainActor
@Observable
public final class LibraryStore {
    public internal(set) var items: [LibraryTitle] = []
    public internal(set) var visibleItems: [LibraryTitle] = []
    public internal(set) var facets = LibraryFacets()
    /// Each source's sync, running or last run. Sources that never synced have none.
    public internal(set) var syncs: [LibrarySource: SyncProgress] = [:]
    public internal(set) var artwork = ArtworkProgress()
    /// Each source's account. Sources without an entry are signed out.
    public internal(set) var accounts: [LibrarySource: AccountState] = [:]
    public internal(set) var downloads: [String: DownloadState] = [:]
    /// Every download that is running, waiting or has failed, in the order they were asked for.
    public internal(set) var downloadOrder: [DownloadTarget] = []
    /// How many downloads are running or waiting. Kept apart from `downloads` so that a view
    /// showing only this number is not redrawn on every step of progress.
    public internal(set) var pendingDownloadCount = 0
    public internal(set) var downloadedItemIDs: Set<String> = []
    /// Titles with a download that Paizo has updated since.
    public internal(set) var outdatedItemIDs: Set<String> = []
    /// When Paizo was last asked whether downloaded files have been updated; nil when never.
    public internal(set) var lastUpdateCheck: Date?
    /// The sources the listed titles came from, without the free ones.
    var sourcesWithTitles: Set<LibrarySource> = []
    public internal(set) var locator: FileLocator
    /// True once `start()` has loaded the stored catalog and account.
    public internal(set) var isLoaded = false
    /// The user's own files that are there but can't be read. What they hold can't be changed until they can (#169).
    public internal(set) var unreadableFiles: Set<UserDataFile> = []
    /// True while the user should hear about them: at launch, and after a change that was refused.
    public var showsUnreadableNotice = false
    /// What the user should hear about old downloads that went to the Trash.
    public internal(set) var trashNotices: [TrashNotice] = []
    /// A download the user asked to delete that is still there, and why. One that only the Trash refused goes for
    /// good when they agree to lose it.
    public var undeletedDownload: (target: DownloadTarget, failure: DeletionFailure)?

    /// Downloads of an earlier account that this library doesn't have, offered for removal.
    public internal(set) var formerFiles: [DownloadedFile] = []
    /// True until the user has read of them, also after a relaunch; the offer itself stays.
    public var tellsOfFormerFiles: Bool {
        didSet { environment.settings.tellsOfFormerFiles = tellsOfFormerFiles }
    }

    /// The Paizo account.
    public var account: AccountState { account(for: .paizo) }

    /// The Paizo sync, until the views know about other sources.
    public internal(set) var sync: SyncProgress {
        get { syncs[.paizo] ?? SyncProgress() }
        set { syncs[.paizo] = newValue }
    }

    public var query = LibraryQuery() {
        didSet {
            let old = Set(visibleItems.map(\.id))
            refreshVisibleItems()
            if !old.isSuperset(of: visibleItems.map(\.id)) { listNumber += 1 }
        }
    }

    public var sortOrder = [KeyPathComparator(\LibraryTitle.titleSortKey)] {
        didSet {
            refreshVisibleItems()
            if sortOrder != oldValue { listNumber += 1 }
        }
    }

    /// Changes when the Mac needs a new list. Not for titles a sync added: a new list starts at its top.
    public private(set) var listNumber = 0

    let environment: LibraryEnvironment
    /// The sources the app can sign in to, each with what talks to it.
    let providers: [LibrarySource: any LibraryProvider]
    let repository: LibraryRepository
    let covers: CoverStore
    let metadataSynchronizer: MetadataSynchronizer
    let tagger = FinderTagger()
    let grouper = EntitlementGrouper()

    var snapshot = CatalogSnapshot()
    var syncTasks: [LibrarySource: Task<Void, Never>] = [:]
    var metadataTask: Task<Void, Never>?
    var builtInCoverTask: Task<Void, Never>?
    var pendingSKUs: [String] = []
    var requestedSKUs: Set<String> = []
    var downloadTasks: [String: Task<Void, Never>] = [:]
    var persistTask: Task<Void, Never>?
    /// Tells the kept passwords that the user asked for something; what they asked for waits for it.
    var userRequest: Task<Void, Never>?
    /// Whose account each store's list came from.
    var owners: LibraryOwners
    let formerDownloads: FormerDownloads
    /// Whether a running full sync lists the account whose titles are known, for the stores that don't say.
    var comparisons: [LibrarySource: AccountComparison<SyncPage>] = [:]
    var updateCheckLog = UpdateCheckLog()
    var updateCheckTask: Task<Void, Never>?
    /// True once the app itself has taken titles out of the library: only then does an empty one empty the lists for
    /// the other apps. One that is empty at launch may only be unread.
    var hasForgottenTitles = false
    /// The map index entries last written; nil until the first write.
    var writtenMapEntries: [MapIndex.Entry]?
    /// The library list last written to the toolkit folder; nil until the first write.
    var writtenLibraryIndex: ScrollkeeperLibrary?

    public convenience init(environment: LibraryEnvironment) {
        self.init(environment: environment, providers: Self.providers(for: environment))
    }

    /// A store that talks to `providers`. Tests add their own.
    init(environment: LibraryEnvironment, providers: [LibrarySource: any LibraryProvider]) {
        self.environment = environment
        self.providers = providers
        repository = LibraryRepository(directory: environment.dataDirectory)
        owners = LibraryOwners(directory: environment.dataDirectory)
        formerDownloads = FormerDownloads(directory: environment.dataDirectory)
        tellsOfFormerFiles = environment.settings.tellsOfFormerFiles
        covers = CoverStore(directory: environment.coversDirectory)
        let sources = Array(providers.values)
        metadataSynchronizer = MetadataSynchronizer(
            storefront: StorefrontClient(http: environment.http), http: environment.http, covers: covers,
            fallback: { keys in
                var found: [ProductMetadata] = []
                for provider in sources { found += await provider.productMetadata(forKeys: keys) }
                return found
            }
        )
        let chosenFolder = ChosenDownloadFolder(settings: environment.settings).open()
        locator = FileLocator(root: chosenFolder ?? environment.defaultDownloadDirectory)
    }

    /// Loads the stored catalog and, for each account whose library has never been fetched to
    /// the end, starts a full sync. Otherwise checks downloaded files for updates.
    public func start() async {
        snapshot = await repository.load()
        unreadableFiles = await repository.unreadableFiles
        showsUnreadableNotice = !unreadableFiles.isEmpty
        updateCheckLog = await repository.loadUpdateChecks()
        lastUpdateCheck = updateCheckLog.latest
        discardOutdatedMetadata()
        restoreAccounts()
        await finishAccountChange()
        // Versions up to 2.2.0 left them behind when the account changed.
        try? await removeTitleIndexes()
        rebuildItems()
        renameFilesSavedUnderPlaceholderNames()
        importFinderTags()
        showRefusedSignIns()
        isLoaded = true
        enqueueMissingMetadata()
        downloadMissingBuiltInCovers()
        await refreshFormerFiles()
        let unsynced = setUpSources.filter { !environment.settings.hasCompletedFullSync(for: $0) }
        unsynced.forEach(startFullSync(of:))
        if unsynced.isEmpty {
            checkForFileUpdates()
        }
    }

    /// The sources this version can talk to, each with its provider.
    nonisolated static func providers(for environment: LibraryEnvironment) -> [LibrarySource: any LibraryProvider] {
        [
            .paizo: PaizoProvider(
                http: environment.http, password: environment.password(of: .paizo),
                checkingHTTP: environment.makeCheckingHTTP
            ),
            .driveThruRPG: DriveThruProvider(
                http: environment.http, password: environment.password(of: .driveThruRPG),
                directory: environment.dataDirectory
            ),
            .myMiniFactory: MyMiniFactoryProvider(directory: environment.dataDirectory)
        ]
    }

    public func account(for source: LibrarySource) -> AccountState {
        accounts[source] ?? .signedOut
    }

    /// True once any store has an account.
    public var hasAnyAccount: Bool { !setUpSources.isEmpty }

    /// True when the library can come from more than one store, so it can be filtered by store.
    public var showsSourceFilter: Bool { listedSources.count > 1 }

    /// The syncs that are running or ended with a failure, in `LibrarySource` order, for the status bar.
    public var visibleSyncs: [(source: LibrarySource, progress: SyncProgress)] {
        LibrarySource.allCases.compactMap { source in
            guard let progress = syncs[source], progress.isRunning || !progress.failure.isEmpty else { return nil }
            return (source, progress)
        }
    }

    /// True while any store's sync runs.
    public var isSyncing: Bool { syncs.values.contains(where: \.isRunning) }

    /// The sources with an account, in `LibrarySource` order.
    public var setUpSources: [LibrarySource] {
        LibrarySource.allCases.filter { providers[$0] != nil && account(for: $0) != .signedOut }
    }

    public func item(id: LibraryTitle.ID?) -> LibraryTitle? {
        id.flatMap { wanted in items.first(where: { $0.id == wanted }) }
    }

    /// The cached cover of a title, or nil when none has been downloaded.
    public func coverURL(for item: LibraryTitle) -> URL? {
        covers.hasCover(sku: item.sku) ? covers.url(sku: item.sku) : nil
    }

    public var downloadDirectory: URL { locator.root }

    /// True while this is the demo library.
    public var isDemo: Bool { environment.isDemo }

    /// Ends the demo library: cancels its downloads and removes its data, which lived in a temporary folder. What
    /// it shared through the App Group stays, for the other apps, until a real library takes the folder over.
    public func endDemo() {
        guard isDemo else { return }
        downloadJobs.map(\.target).forEach(cancelDownload)
        try? FileManager.default.removeItem(at: environment.dataDirectory)
    }

    /// Moves future downloads to another folder. Files already downloaded stay where they are.
    public func setDownloadDirectory(_ url: URL) {
        ChosenDownloadFolder(settings: environment.settings).remember(url)
        locator = FileLocator(root: url)
        refreshDownloadedItems()
    }

    public func resetDownloadDirectory() {
        ChosenDownloadFolder(settings: environment.settings).forget()
        locator = FileLocator(root: environment.defaultDownloadDirectory)
        refreshDownloadedItems()
    }

    /// Metadata fetched by a version that knew fewer fields is dropped so it is fetched again.
    /// Cover artwork is kept; only the storefront details are asked for anew.
    private func discardOutdatedMetadata() {
        guard environment.settings.metadataVersion != ProductMetadata.schemaVersion else { return }
        snapshot.metadata = [:]
        environment.settings.metadataVersion = ProductMetadata.schemaVersion
    }

    /// Gives files downloaded under a placeholder name the name their edition has now (#40).
    func renameFilesSavedUnderPlaceholderNames() {
        let moves = PlaceholderFileRenames.moves(for: items, original: snapshot.entitlements, locator: locator)
        if PlaceholderFileRenames.perform(moves) > 0 {
            refreshDownloadedItems()
        }
    }

    /// Rebuilds titles from the snapshot after entitlements, metadata or tags changed.
    func rebuildItems() {
        items = grouper.makeItems(from: snapshot.adding(environment.builtInTitles), reusing: items)
        sourcesWithTitles = Set(snapshot.entitlements.map(\.source))
        refreshDownloadedItems()
    }

    func refreshDownloadedItems() {
        downloadedItemIDs = locator.downloadedItemIDs(among: items)
        outdatedItemIDs = locator.outdatedItemIDs(among: items.filter { downloadedItemIDs.contains($0.id) })
        refreshVisibleItems()
        writeMapIndexIfChanged()
        writeLibraryIndexIfChanged()
    }

    func refreshVisibleItems() {
        facets = LibraryFacets(items: items, downloadedIDs: downloadedItemIDs)
        let downloads = LibraryDownloads(downloaded: downloadedItemIDs, outdated: outdatedItemIDs)
        visibleItems = query.filter(items, downloads: downloads).sorted(using: sortOrder)
    }

    /// Queues a repository write off the main actor. Writes run in order, and each one stores the
    /// complete data, so a write that fails is made good by the next.
    func persist(_ write: @escaping @Sendable (LibraryRepository) async throws -> Void) {
        let repository = repository
        let previous = persistTask
        persistTask = Task.detached {
            await previous?.value
            try? await write(repository)
        }
    }
}
