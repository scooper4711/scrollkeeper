import Foundation
import ScrollkeeperFiles

extension LibraryStore {
    /// Fetches every entitlement of every account. Entitlements a store no longer lists are dropped when its
    /// sync completes. Only for a button: what the app does by itself uses `startFullSync(of:)`.
    public func startFullSync() {
        noteUserRequest()
        setUpSources.forEach(startFullSync(of:))
    }

    /// Fetches every entitlement of one source.
    func startFullSync(of source: LibrarySource) {
        startFullSync(of: source, concurrentPages: CatalogSynchronizer.concurrentPages)
    }

    /// A full sync of the source that asks for `concurrentPages` pages at a time.
    func startFullSync(of source: LibrarySource, concurrentPages: Int) {
        guard let provider = providers[source] else { return }
        runSync(of: source) { store in
            let seen = SeenIdentifiers()
            await store.beginListing(of: source)
            try await provider.fetchAll(pagesAtOnce: concurrentPages) { page in
                await seen.insert(page.entitlements.map(\.packageID))
                await store.receive(page, from: source)
            }
            try await store.completeFullSync(of: source, seen: seen.all)
        }
    }

    /// Fetches, for every account, only entitlements newer than the ones already known. A library that isn't known
    /// to the end is listed in full instead: a refresh stops at the first known page, so it would miss the rest.
    public func startRefresh() {
        noteUserRequest()
        setUpSources.forEach(startRefresh(of:))
    }

    /// Starts the source's failed sync again, as the kind it was, and leaves the other stores alone (#221).
    public func tryAgain(_ source: LibrarySource) {
        noteUserRequest()
        if syncs[source]?.isRefresh == true {
            startRefresh(of: source)
        } else {
            startFullSync(of: source)
        }
    }

    private func startRefresh(of source: LibrarySource) {
        guard let provider = providers[source], environment.settings.hasCompletedFullSync(for: source) else {
            return startFullSync(of: source)
        }
        let known = Set(snapshot.entitlements.filter { $0.source == source }.map(\.packageID))
        let progress = SyncProgress(isRunning: true, total: syncs[source]?.total ?? 0, isRefresh: true)
        runSync(of: source, from: progress) { store in
            try await provider.fetchNew(knownIDs: known) { page in
                await store.merge(page, from: source)
            }
            store.environment.settings.markFullSyncCompleted(for: source)
        }
    }

    /// The user pressed a button that asks a store for something. After sign-ins that a store left unanswered, its
    /// password or key may then be sent once more.
    func noteUserRequest() {
        userRequest = Task { [environment] in
            for password in environment.passwords.values { await password.userAsked() }
        }
    }

    /// Stops the running syncs. What was fetched so far is kept.
    public func cancelSync() {
        syncTasks.values.forEach { $0.cancel() }
    }

    /// Waits for the running syncs, update check and artwork fetch, if any. Used by tests.
    public func waitUntilIdle() async {
        // A finished sync can start an update check, and that in turn a sync.
        var awaited: [Task<Void, Never>]
        repeat {
            awaited = Array(syncTasks.values)
            for task in awaited { await task.value }
            await updateCheckTask?.value
        } while Set(awaited) != Set(syncTasks.values)
        await metadataTask?.value
        await builtInCoverTask?.value
        await persistTask?.value
    }

    /// Runs `work` as the source's one sync, starting from `progress` (a full sync's when not given).
    private func runSync(
        of source: LibrarySource,
        from progress: SyncProgress? = nil,
        _ work: @escaping @Sendable (LibraryStore) async throws -> Void
    ) {
        let previous = syncs[source] ?? SyncProgress()
        // While a change of account isn't finished, nothing may be added to the old account's list.
        guard !previous.isRunning, isListOfItsAccount(source) else { return }
        var started = progress ?? SyncProgress(isRunning: true, fetched: 0, total: previous.total)
        started.source = source
        syncs[source] = started
        syncTasks[source] = Task { [weak self] in
            guard let self else { return }
            var failure: Error?
            await userRequest?.value
            do {
                try await work(self)
            } catch {
                failure = error
            }
            finishSync(of: source, failure: failure)
            // Only after a sync that ran to its end, so that canceling one does not start another.
            if failure == nil {
                await refreshFormerFiles()
                checkForFileUpdates()
            }
        }
    }

    private func finishSync(of source: LibrarySource, failure: Error?) {
        syncs[source, default: SyncProgress()].stop(for: failure)
        let entitlements = snapshot.entitlements
        persist { try await $0.save(entitlements: entitlements) }
    }

    /// Only DriveThruRPG's account is known by nothing but what it lists.
    private func beginListing(of source: LibrarySource) {
        guard source == .driveThruRPG else { return }
        let known = snapshot.entitlements.filter { $0.source == source }.map(\.packageID)
        comparisons[source] = AccountComparison(known: Set(known))
    }

    /// Adds a page of a full listing, unless it may be another account's than the titles that are known.
    private func receive(_ page: SyncPage, from source: LibrarySource) {
        let ready = comparisons[source]?.take(page, listing: page.entitlements.map(\.packageID)) ?? [page]
        ready.forEach { merge($0, from: source) }
        if ready.isEmpty { showProgress(of: source, at: page) }
    }

    /// Adds a page fetched from `source`: known entitlements are updated in place, new ones are added. Each one is
    /// stamped with `source` and matched only among that source's, so that no store can replace another's.
    func merge(_ page: SyncPage, from source: LibrarySource) {
        var positions: [String: Int] = [:]
        for (index, entitlement) in snapshot.entitlements.enumerated() where entitlement.source == source {
            positions[entitlement.packageID] = index
        }
        var added: [Entitlement] = []
        for var entitlement in page.entitlements {
            entitlement.source = source
            if let index = positions[entitlement.packageID] {
                snapshot.entitlements[index] = entitlement
            } else {
                added.append(entitlement)
            }
        }
        let isRefresh = syncs[source]?.isRefresh == true
        if isRefresh, !added.isEmpty {
            // Until the refresh reaches its end, older new titles may be missing below these. Noted before these can
            // be saved, because nothing runs at the end of a check when the system ends the app (#177).
            environment.settings.forgetFullSync(for: source)
        }
        snapshot.entitlements.append(contentsOf: added)
        if isRefresh { syncs[source]?.newDownloads += added.count }
        showProgress(of: source, at: page)
        rebuildItems()
        enqueueMissingMetadata()
    }

    private func showProgress(of source: LibrarySource, at page: SyncPage) {
        var progress = syncs[source] ?? SyncProgress()
        // Pages in order give their number; a store without a total shows the pages read instead.
        progress.pagesChecked = max(progress.pagesChecked, page.pageNumber)
        progress.fetched = page.fetchedCount
        progress.total = page.totalCount
        syncs[source] = progress
    }

    /// Called when every page of the source has been fetched: drops what it no longer lists.
    private func completeFullSync(of source: LibrarySource, seen: Set<String>) async throws {
        if let pages = comparisons[source]?.otherAccountsPages {
            try await replaceList(of: source, with: pages)
        }
        environment.settings.markFullSyncCompleted(for: source)
        snapshot.entitlements.removeAll { $0.source == source && !seen.contains($0.packageID) }
        hasForgottenTitles = true
        if providers[source]?.supportsFileStatusLookups == true {
            recordListing(seen: seen)
        }
        rebuildItems()
    }

    /// Queues storefront lookups for titles that have no metadata or whose cover is missing.
    func enqueueMissingMetadata() {
        let missing = Set(items.filter(isLookedUp).map(\.sku)).filter { sku in
            !sku.isEmpty && !requestedSKUs.contains(sku) && needsMetadata(sku)
        }
        guard !missing.isEmpty else { return }
        requestedSKUs.formUnion(missing)
        pendingSKUs.append(contentsOf: missing.sorted())
        artwork.total += missing.count
        if metadataTask == nil {
            metadataTask = Task { [weak self] in await self?.drainMetadataQueue() }
        }
    }

    /// Takes the titles of signed-out stores out of the line. They are asked for again once their store has an account.
    func forgetSignedOutLookups() {
        let signedOut = Set(items.filter { !isLookedUp($0) }.map(\.sku))
        pendingSKUs.removeAll(where: signedOut.contains)
        requestedSKUs.subtract(signedOut)
    }

    /// True when one of the stores the title came from has an account. Nothing is looked up for the others.
    private func isLookedUp(_ item: LibraryTitle) -> Bool {
        item.editions.contains { account(for: $0.entitlement.source) != .signedOut }
    }

    /// Downloads the covers of the built-in titles that have none stored: each shows the cover of the book it
    /// supplements (`BuiltInTitles`), which the storefront doesn't give it. A failed download leaves the placeholder
    /// until the next launch.
    func downloadMissingBuiltInCovers() {
        let missing = environment.builtInTitles.map(\.metadata).filter { metadata in
            !metadata.coverURL.isEmpty && !covers.hasCover(sku: metadata.sku)
        }
        guard !missing.isEmpty, builtInCoverTask == nil else { return }
        let synchronizer = metadataSynchronizer
        builtInCoverTask = Task { [weak self] in
            for metadata in missing { await synchronizer.downloadCover(for: metadata) }
            self?.builtInCoverTask = nil
            self?.rebuildItems()
        }
    }

    private func needsMetadata(_ sku: String) -> Bool {
        guard !BuiltInTitles.contains(sku: sku) else { return false }
        guard let known = snapshot.metadata[sku] else { return true }
        return !known.coverURL.isEmpty && !covers.hasCover(sku: sku)
    }

    private func drainMetadataQueue() async {
        var batchesSinceSave = 0
        while !pendingSKUs.isEmpty, !Task.isCancelled {
            let batch = Array(pendingSKUs.prefix(StorefrontClient.batchSize))
            pendingSKUs.removeFirst(batch.count)
            let found = await metadataSynchronizer.fetch(metadataRequests(for: batch))
            for metadata in found {
                snapshot.metadata[metadata.sku] = metadata
            }
            // Not described yet: asked for again by the next page or sync.
            let answered = Set(found.map(\.sku))
            requestedSKUs.subtract(batch.filter { LibrarySource.isStoreOnlyKey($0) && !answered.contains($0) })
            artwork.done += batch.count
            rebuildItems()
            batchesSinceSave += 1
            if batchesSinceSave >= Self.metadataBatchesPerSave {
                batchesSinceSave = 0
                saveMetadata()
            }
        }
        saveMetadata()
        artwork = ArtworkProgress()
        metadataTask = nil
    }

    private func metadataRequests(for skus: [String]) -> [MetadataRequest] {
        let fallbacks = Dictionary(items.map { ($0.sku, $0.fallbackImageURL) }, uniquingKeysWith: { first, _ in first })
        return skus.map { MetadataRequest(sku: $0, fallbackImageURL: fallbacks[$0] ?? "") }
    }

    private func saveMetadata() {
        let metadata = snapshot.metadata
        persist { try await $0.save(metadata: metadata) }
    }

    private static let metadataBatchesPerSave = 20
}

/// Collects the identifiers seen during a full sync, across concurrently fetched pages.
private actor SeenIdentifiers {
    private(set) var all: Set<String> = []

    func insert(_ identifiers: [String]) {
        all.formUnion(identifiers)
    }
}
