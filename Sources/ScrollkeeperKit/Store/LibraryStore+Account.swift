import Foundation
import TablesideAccounts

extension LibraryStore {
    /// Verifies the Paizo account and, when accepted, stores it and starts the first sync.
    public func signIn(email: String, password: String) async {
        let credentials = Credentials(
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password
        )
        guard credentials.isComplete else {
            account = .failed(message: "Enter both the email address and the password of your Paizo account.")
            return
        }
        await signIn(to: .paizo, with: credentials)
    }

    /// Verifies the DriveThruRPG application key and, when accepted, stores it and starts the first sync.
    public func signIn(applicationKey: String) async {
        let key = applicationKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            accounts[.driveThruRPG] = .failed(message: "Enter the application key from your DriveThruRPG account.")
            return
        }
        await signIn(to: .driveThruRPG, with: .applicationKey(key))
    }

    /// Verifies the account with the source and, when accepted, stores it and starts the source's first sync.
    public func signIn(to source: LibrarySource, with credentials: Credentials) async {
        guard let provider = providers[source] else {
            let error = SourceUnavailableError(operation: "Signing in", store: source.label)
            accounts[source] = .failed(message: FailureMessage.text(for: error))
            return
        }
        accounts[source] = .verifying
        do {
            try await provider.signIn(with: credentials)
            try environment.credentials(for: source).save(credentials)
            accounts[source] = .signedIn(email: credentials.email)
            if !environment.settings.hasCompletedFullSync(for: source) {
                startFullSync(of: source)
            }
        } catch {
            accounts[source] = .failed(message: FailureMessage.text(for: error))
        }
    }

    /// Forgets the source's account and what came from it: the stored credentials and its entitlements. When it
    /// was the last account, the rest of the library goes too (the metadata, the covers and the update checks), so
    /// that nothing of the accounts stays on the device. The next sign-in to the source starts a full sync.
    /// The user's tags and downloaded files are kept, so removing the account and signing in again (after a
    /// password change, say) loses nothing the user made.
    public func signOut(from source: LibrarySource = .paizo) async {
        do {
            try environment.credentials(for: source).delete()
        } catch {
            accounts[source] = .failed(message: error.localizedDescription)
            return
        }
        accounts[source] = .signedOut
        let isLastAccount = !LibrarySource.allCases.contains { $0 != source && hasAccount($0) }
        if isLastAccount {
            await stopAccountWork()
        } else {
            await stopWork(of: source)
        }
        if case .signedIn = account(for: source) {
            // Signed in again while the old work stopped: a full sync replaces what the old account listed.
            startFullSync(of: source)
            return
        }
        await providers[source]?.forgetLibrary()
        if isLastAccount {
            forgetLibrary()
        } else {
            forgetEntitlements(of: source)
        }
        // Only now: a sync that ran to its end while being stopped has marked itself complete.
        environment.settings.forgetFullSync(for: source)
        if !showsSourceFilter {
            query.clearSource()
        }
    }

    /// The email of the stored Paizo account, or an empty string.
    public var storedEmail: String {
        environment.credentials(for: .paizo).load()?.email ?? ""
    }

    /// Takes each stored account as signed in; it is checked when it is next used.
    func restoreAccounts() {
        for source in LibrarySource.allCases where providers[source] != nil {
            if let stored = environment.credentials(for: source).load(), stored.isComplete {
                accounts[source] = .signedIn(email: stored.email)
            }
        }
    }

    /// Stops everything that talks to the stores and waits for it, so that no late page or cover lands afterwards.
    private func stopAccountWork() async {
        cancelSync()
        metadataTask?.cancel()
        updateCheckTask?.cancel()
        cancelAllDownloads()
        await waitUntilIdle()
    }

    /// True when the source has an account: signed in, or stored while a sign-in to it is checked or has failed
    /// (after a password change, say). Such an account's library stays when another source's is removed.
    private func hasAccount(_ source: LibrarySource) -> Bool {
        if case .signedIn = account(for: source) {
            return true
        }
        return environment.credentials(for: source).load()?.isComplete == true
    }

    /// Stops the source's sync, its downloads and, for a source that answers them, the update checks. Waits only
    /// for that work: another source's sync goes on.
    private func stopWork(of source: LibrarySource) async {
        let sync = syncTasks[source]
        sync?.cancel()
        var updateCheck: Task<Void, Never>?
        if providers[source]?.supportsFileStatusLookups == true {
            updateCheck = updateCheckTask
            updateCheck?.cancel()
        }
        for job in downloadJobs where job.state.isPending && job.target.remote.source == source {
            cancelDownload(job.target)
        }
        await sync?.value
        await updateCheck?.value
        await persistTask?.value
    }

    /// Drops the source's entitlements, and the descriptions of the titles only they named: a title bought from
    /// another store too keeps its description. Adding the account again then describes its titles afresh.
    private func forgetEntitlements(of source: LibrarySource) {
        syncs[source] = nil
        let removed = Set(snapshot.entitlements.filter { $0.source == source }.map(\.resolvedSKU))
        snapshot.entitlements.removeAll { $0.source == source }
        let remaining = Set(snapshot.entitlements.map(\.resolvedSKU))
        let dropped = removed.subtracting(remaining)
        dropped.forEach { snapshot.metadata[$0] = nil }
        // Asked again when the account comes back, even in this launch.
        requestedSKUs.subtract(dropped)
        let entitlements = snapshot.entitlements
        let metadata = snapshot.metadata
        persist {
            try await $0.save(entitlements: entitlements)
            try await $0.save(metadata: metadata)
        }
        rebuildItems()
    }

    private func forgetLibrary() {
        snapshot = CatalogSnapshot(tags: snapshot.tags, choices: snapshot.choices)
        updateCheckLog = UpdateCheckLog()
        lastUpdateCheck = nil
        pendingSKUs = []
        requestedSKUs = []
        syncs = [:]
        artwork = ArtworkProgress()
        covers.removeAll()
        persist { try await $0.removeAccountData() }
        rebuildItems()
    }
}
