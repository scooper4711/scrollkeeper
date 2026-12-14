import Foundation

/// Finding out whether a store has replaced files that are downloaded here: only stores that answer such
/// lookups (Paizo) are asked. How much is asked, and how often, is decided by `UpdateCheckPolicy`.
extension LibraryStore {
    /// Checks downloaded editions nobody is waiting for: those most overdue, within the day's
    /// allowance. A library downloaded nearly in full is listed again instead, once a month.
    public func checkForFileUpdates() {
        let sources = lookupSources.filter { environment.settings.hasCompletedFullSync(for: $0) }
        guard !sources.isEmpty else { return }
        let downloaded = items.filter { downloadedItemIDs.contains($0.id) }
        let plan = environment.updateCheckPolicy.backgroundPlan(
            for: candidates(in: downloaded, from: sources), log: updateCheckLog, now: environment.now()
        )
        switch plan {
        case .listing:
            for source in sources {
                startFullSync(of: source, concurrentPages: environment.updateCheckPolicy.listingConcurrentPages)
            }
        case let .lookups(packageIDs):
            runFileChecks(packageIDs)
        }
    }

    /// Checks the downloaded editions of a title the user is looking at, unless they were
    /// checked within the last day.
    public func checkForFileUpdates(of item: LibraryTitle) {
        let sources = lookupSources
        guard !sources.isEmpty else { return }
        runFileChecks(candidates(in: [item], from: sources).map(\.packageID))
    }

    /// Notes that the whole library has just been listed, which checks every edition at once.
    func recordListing(seen: Set<String>) {
        updateCheckLog.lastListing = environment.now()
        updateCheckLog.lastChecked = updateCheckLog.lastChecked.filter { seen.contains($0.key) }
        saveUpdateCheckLog()
    }

    /// Checks run one after another, so an edition asked about twice is looked up once.
    private func runFileChecks(_ packageIDs: [String]) {
        guard !packageIDs.isEmpty else { return }
        let previous = updateCheckTask
        let policy = environment.updateCheckPolicy
        let fetcher = FileStatusFetcher(client: lookupRouter(), concurrentLookups: policy.concurrentLookups)
        updateCheckTask = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            let due = policy.checkable(packageIDs, log: updateCheckLog, now: environment.now())
            apply(await fetcher.fetch(due))
        }
    }

    private func apply(_ statuses: [FileStatus]) {
        guard !statuses.isEmpty else { return }
        let found = Dictionary(statuses.map { ($0.packageID, $0) }, uniquingKeysWith: { first, _ in first })
        let now = environment.now()
        for index in snapshot.entitlements.indices {
            guard let status = found[snapshot.entitlements[index].packageID] else { continue }
            snapshot.entitlements[index].apply(status)
            updateCheckLog.lastChecked[status.packageID] = now
        }
        rebuildItems()
        let entitlements = snapshot.entitlements
        persist { try await $0.save(entitlements: entitlements) }
        saveUpdateCheckLog()
    }

    private func saveUpdateCheckLog() {
        lastUpdateCheck = updateCheckLog.latest
        let log = updateCheckLog
        persist { try await $0.save(updateChecks: log) }
    }

    /// The signed-in sources that answer lookups.
    private var lookupSources: Set<LibrarySource> {
        Set(LibrarySource.allCases.filter { source in
            guard case .signedIn = account(for: source) else { return false }
            return providers[source]?.supportsFileStatusLookups == true
        })
    }

    /// Sends each lookup to the source of its edition.
    private func lookupRouter() -> FileStatusRouter {
        let sources = Dictionary(
            snapshot.entitlements.map { ($0.packageID, $0.source) }, uniquingKeysWith: { first, _ in first }
        )
        return FileStatusRouter(providers: providers, sources: sources)
    }

    /// The downloaded editions from `sources` among the editions of `titles`.
    private func candidates(in titles: [LibraryTitle], from sources: Set<LibrarySource>) -> [CheckCandidate] {
        titles.flatMap { item in
            item.editions
                // Paizo's library doesn't know the built-in titles, so it can't say whether they changed.
                .filter { !BuiltInTitles.contains($0.entitlement) && sources.contains($0.entitlement.source) }
                .filter { locator.isDownloaded(locator.target(for: $0, in: item)) }
                .map { edition in
                    let entitlement = edition.entitlement
                    let dates = [item.metadata.releaseDate, entitlement.dateUpdated, entitlement.dateGranted]
                    return CheckCandidate(
                        packageID: entitlement.packageID,
                        lastActivity: dates.compactMap { $0 }.max() ?? .distantPast
                    )
                }
        }
    }
}

/// Answers a lookup by asking the provider of the edition's source.
struct FileStatusRouter: FileStatusLookup {
    let providers: [LibrarySource: any LibraryProvider]
    /// The source of each known edition, by package identifier.
    let sources: [String: LibrarySource]

    func fetchFileStatus(packageID: String) async throws -> FileStatus {
        guard let source = sources[packageID], let provider = providers[source] else {
            let store = sources[packageID]?.label ?? "the store it came from"
            throw SourceUnavailableError(operation: "Checking \(packageID) for an update", store: store)
        }
        return try await provider.fetchFileStatus(packageID: packageID)
    }
}
