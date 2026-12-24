import Foundation
import ScrollkeeperFiles

/// What another account left on the device, offered for removal and never removed unasked (#185).
extension LibraryStore {
    /// Notes the source's downloads as `owner`'s, before the list that names them goes.
    func noteDownloads(of source: LibrarySource, owner: String) async throws {
        let free = Set(environment.builtInTitles.map(\.entitlement.packageID))
        let own = targets { $0.source == source && !free.contains($0.packageID) }.map(\.localURL)
        let (former, root) = (formerDownloads, locator.root)
        // Measuring unpacked archives reads many files; keep it off the main actor.
        let isLeavingFiles = try await Task.detached {
            try former.note(DownloadedFile.present(of: own, below: root), from: source.rawValue, of: owner)
        }.value
        if isLeavingFiles { tellsOfFormerFiles = true }
    }

    /// Looks up what there is to offer: nothing before a store's list is known to its end.
    public func refreshFormerFiles() async {
        let owners = ownersWithWholeList
        let present = targets { _ in true }.map(\.localURL)
        let (former, root) = (formerDownloads, locator.root)
        let found = await Task.detached { former.offered(to: owners, present: present, below: root) }.value
        formerFiles = owners == ownersWithWholeList ? found : []
    }

    /// Removes what is offered at this moment and nothing else. Throws when some of it is still there.
    public func removeFormerFiles() async throws {
        await refreshFormerFiles()
        let left = await remove(formerFiles)
        refreshDownloadedItems()
        await refreshFormerFiles()
        if !left.isEmpty { throw SignInFailure(message: LibraryOwners.filesNotRemoved) }
    }

    func remove(_ files: [DownloadedFile]) async -> [DownloadedFile] {
        let (former, removal, root) = (formerDownloads, environment.removal, locator.root)
        return await Task.detached { former.remove(files, below: root, by: removal) }.value
    }

    /// Where the editions `includes` accepts are kept, downloaded or not.
    func targets(where includes: (Entitlement) -> Bool) -> [DownloadTarget] {
        items.flatMap { item in
            item.editions.filter { includes($0.entitlement) }.map { locator.target(for: $0, in: item) }
        }
    }

    /// Cancels the source's downloads and waits: one that is being unpacked still ends up on the disk. Those that
    /// were cut off or failed go too: they would be tried again for a library that is no longer here.
    func stopDownloads(of source: LibrarySource) async {
        let jobs = downloadJobs.filter { $0.target.remote.source == source }
        let tasks = jobs.compactMap { downloadTasks[$0.id] }
        jobs.forEach { cancelDownload($0.target) }
        for task in tasks { await task.value }
    }

    /// The signed-in stores whose list is complete and their account's. A key names nobody, so any entry of its
    /// store's is another account's, once there are titles to compare with.
    private var ownersWithWholeList: [String: String] {
        let whole = setUpSources.filter { source in
            environment.settings.hasCompletedFullSync(for: source) && syncs[source]?.isRunning != true
        }
        return whole.reduce(into: [:]) { owners, source in
            guard isListOfItsAccount(source) else { return }
            let hasTitles = sourcesWithTitles.contains(source)
            owners[source.rawValue] = self.owners.owner(of: source.rawValue) ?? (hasTitles ? "key" : nil)
        }
    }
}
