import Foundation
import TablesideAccounts

extension LibraryStore {
    /// Checks the account with the source in a session of its own, keeps it, signs the source's working session
    /// in with it and starts the source's first sync. Throws `SignInFailure` with the reason when the source
    /// refuses it or it can't be kept, and `CancellationError` when the task was canceled before it was kept;
    /// either way the account stays as it was, signed in with the old password included (Update Password…).
    public func signIn(to source: LibrarySource, with credentials: Credentials) async throws {
        guard credentials.isComplete else {
            throw SignInFailure(message: source == .paizo
                ? "Enter both the email address and the password of your Paizo account."
                : "Enter the \(source.secretName) from your \(source.label) account.")
        }
        guard let provider = providers[source] else {
            throw SignInFailure(SourceUnavailableError(operation: "Signing in", store: source.label))
        }
        do {
            try await provider.checkSignIn(with: credentials)
        } catch {
            throw Task.isCancelled ? CancellationError() : SignInFailure(error)
        }
        try Task.checkCancellation()
        do {
            try environment.credentials(for: source).save(credentials)
        } catch {
            throw SignInFailure(error)
        }
        accounts[source] = .signedIn(email: credentials.isApplicationKey ? nil : credentials.email)
        // The working session may still hold the old account's. Failing here is harmless: the sync signs in
        // again with the account just kept.
        try? await provider.signIn(with: credentials)
        if !environment.settings.hasCompletedFullSync(for: source) {
            startFullSync(of: source)
        }
    }

    /// Forgets the source's account and what came from it: the stored credentials and its entitlements. When it
    /// was the last account, the rest of the library goes too (the metadata, the covers and the update checks), so
    /// that nothing of the accounts stays on the device. The next sign-in to the source starts a full sync.
    /// The user's tags and downloaded files are kept, so removing the account and signing in again (after a
    /// password change, say) loses nothing the user made.
    /// Throws when the stored credentials can't be removed; the account then stays as it is.
    public func signOut(from source: LibrarySource = .paizo) async throws {
        try environment.credentials(for: source).delete()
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
                accounts[source] = .signedIn(email: stored.isApplicationKey ? nil : stored.email)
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

    /// True when the source has an account: signed in, or kept in the Keychain. Such an account's library stays
    /// when another source's is removed.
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

/// Why a sign-in failed, in the words the library shows for the error.
public struct SignInFailure: Error, LocalizedError, Equatable {
    public let message: String

    init(_ error: Error) {
        message = FailureMessage.text(for: error)
    }

    init(message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}
