import Foundation
import ScrollkeeperFiles
import TablesideAccounts

/// Whose list is on the device (#185). Sign Out keeps the list; it goes when another account has signed in. Only
/// Paizo's list has an owner: a DriveThruRPG key doesn't say whose it is, so there a full sync decides by what it lists
/// (`AccountComparison`).
extension LibraryStore {
    /// The sources with an account or with titles in the list, in `LibrarySource` order.
    public var listedSources: [LibrarySource] {
        LibrarySource.allCases.filter { sourcesWithTitles.contains($0) || setUpSources.contains($0) }
    }

    /// The sources whose titles are listed while nobody is signed in to them.
    public var signedOutSources: [LibrarySource] {
        LibrarySource.allCases.filter { sourcesWithTitles.contains($0) && account(for: $0) == .signedOut }
    }

    /// False while the source's list is another account's than the one signed in, because the change isn't finished.
    func isListOfItsAccount(_ source: LibrarySource) -> Bool {
        owners.isList(of: source.rawValue, usableBy: signedInOwner(of: source))
    }

    /// Before an account is kept: when the list is another one's, notes what that one had downloaded.
    func prepareChange(of source: LibrarySource, to email: String) async throws {
        guard source == .paizo else { return }
        let present = owners.owner(of: source.rawValue) ?? signedInOwner(of: source) ?? LibraryOwners.nobody
        if present != LibraryOwners.owner(email: email) {
            try await noteDownloads(of: source, owner: present)
        }
    }

    /// Gives a list without an owner one, before the account changes: the signed-in account, or nobody.
    func markOwner(of source: LibrarySource) throws {
        guard source == .paizo else { return }
        try owners.markList(of: source.rawValue, signedIn: signedInOwner(of: source))
    }

    /// At launch: finishes a change of account that was cut off, and gives a released version's list its owner.
    func finishAccountChange() async {
        guard signedInOwner(of: .paizo) != nil else { return }
        try? markOwner(of: .paizo)
        if !isListOfItsAccount(.paizo) {
            await replaceList(of: .paizo)
        }
    }

    /// Forgets the list of the account before, and makes the signed-in one the owner of the empty list. Downloaded
    /// files, tags and choices stay. When a step fails, the list keeps an owner that isn't this account, so nothing
    /// is listed (`runSync`) and the next launch or sign-in tries again.
    func replaceList(of source: LibrarySource) async {
        let before = owners.owner(of: source.rawValue) ?? LibraryOwners.nobody
        await stopWork(ofAccount: source)
        await stopDownloads(of: source)
        // Again, for a download that ended since `prepareChange`. At launch there are no titles yet, and that entry
        // stays as it is.
        try? await noteDownloads(of: source, owner: before)
        // Only now: a sync that ran to its end while being stopped has marked itself complete.
        environment.settings.forgetFullSync(for: source)
        // Goes on without it: the owner is then still the account before, which isn't this one either.
        try? owners.setOwner(LibraryOwners.nobody, of: source.rawValue)
        await providers[source]?.endSession()
        do {
            try await forgetList(of: source)
            // A list that can't be deleted doesn't stop the change: the next launch tries again.
            try? await removeTitleIndexes()
            // Signed out meanwhile: the empty list stays nobody's.
            guard let account = signedInOwner(of: source) else { return }
            try owners.setOwner(account, of: source.rawValue)
        } catch {
            syncs[source] = SyncProgress(source: source, failure: LibraryOwners.listNotReplaced)
        }
    }

    /// The hash of the signed-in Paizo account's address; nil when signed out, and for the other sources.
    private func signedInOwner(of source: LibrarySource) -> String? {
        guard source == .paizo, case .signedIn(let email?) = account(for: source) else { return nil }
        return LibraryOwners.owner(email: email)
    }

    /// Forgets what the source listed: its entitlements, or the whole library when no other source has an account or
    /// titles in it. Throws when the list is still on the disk.
    private func forgetList(of source: LibrarySource) async throws {
        // Not `sourcesWithTitles`: at launch the titles aren't built yet.
        let listed = Set(snapshot.entitlements.map(\.source))
        let isOnlyOne = !LibrarySource.allCases.contains { $0 != source && (hasAccount($0) || listed.contains($0)) }
        if isOnlyOne {
            try await forgetLibrary()
        } else {
            try await forgetEntitlements(of: source)
        }
    }

    /// Drops the source's entitlements, and the descriptions of the titles only they named: a title bought from
    /// another store too keeps its description.
    private func forgetEntitlements(of source: LibrarySource) async throws {
        syncs[source] = nil
        dropEntitlements(of: source)
        try await saveCatalog()
    }

    /// A full listing has shown another account than the one whose titles are known: those give way to `pages`, and
    /// what was downloaded for them is noted. Throws, with the list as it was, when it can't be.
    func replaceList(of source: LibrarySource, with pages: [SyncPage]) async throws {
        await stopDownloads(of: source)
        do {
            try await noteDownloads(of: source, owner: LibraryOwners.nobody)
        } catch {
            throw SignInFailure(message: LibraryOwners.listNotReplaced)
        }
        dropEntitlements(of: source)
        pages.forEach { merge($0, from: source) }
        let listed = Set(snapshot.entitlements.filter { $0.source == source }.map(\.resolvedSKU))
        // An empty listing shows no account, and could be a mistake of the store's.
        if !listed.isEmpty { await providers[source]?.forgetLibrary(keeping: listed) }
        try await saveCatalog()
        // A list that can't be deleted doesn't stop the change: the next launch tries again.
        try? await removeTitleIndexes()
    }

    private func dropEntitlements(of source: LibrarySource) {
        let removed = Set(snapshot.entitlements.filter { $0.source == source }.map(\.resolvedSKU))
        snapshot.entitlements.removeAll { $0.source == source }
        let remaining = Set(snapshot.entitlements.map(\.resolvedSKU))
        let dropped = removed.subtracting(remaining)
        dropped.forEach { snapshot.metadata[$0] = nil }
        // Asked again when a new account lists them too, even in this launch.
        requestedSKUs.subtract(dropped)
        hasForgottenTitles = true
        rebuildItems()
    }

    private func saveCatalog() async throws {
        let entitlements = snapshot.entitlements
        let metadata = snapshot.metadata
        try await persistNow {
            try await $0.save(entitlements: entitlements)
            try await $0.save(metadata: metadata)
        }
    }

    func forgetLibrary() async throws {
        snapshot = CatalogSnapshot(tags: snapshot.tags, choices: snapshot.choices)
        (updateCheckLog, lastUpdateCheck) = (UpdateCheckLog(), nil)
        (pendingSKUs, requestedSKUs) = ([], [])
        (syncs, artwork) = ([:], ArtworkProgress())
        covers.removeAll()
        hasForgottenTitles = true
        rebuildItems()
        // The free titles are in every library.
        downloadMissingBuiltInCovers()
        try await persistNow { try await $0.removeAccountData() }
    }

    /// Like `persist`, but waits for the write and passes its failure on.
    func persistNow(_ write: @Sendable (LibraryRepository) async throws -> Void) async throws {
        await persistTask?.value
        try await write(repository)
    }
}
