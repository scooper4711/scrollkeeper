import Foundation
import TablesideAccounts

extension LibraryStore {
    /// Checks the account with the source in a session of its own, keeps it, signs the source's working session
    /// in with it and starts the source's first sync. A Paizo account with another email than the kept one
    /// replaces it: the old account's titles go, as at Sign Out, and a full sync lists the new one's. Throws
    /// `SignInFailure` with the reason when the source refuses it or it can't be kept, and `CancellationError` when
    /// the task was canceled before it was kept; either way the account stays as it was, signed in with the old
    /// password included (Update Password…).
    public func signIn(to source: LibrarySource, with credentials: Credentials) async throws {
        guard credentials.isComplete else {
            throw SignInFailure(message: source == .paizo
                ? "Enter both the email address and the password of your Paizo Library account."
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
        let replacesAnotherAccount = isAnotherAccount(credentials, than: environment.credentials(for: source).load())
        do {
            try environment.credentials(for: source).save(credentials)
        } catch {
            throw SignInFailure(error)
        }
        markSignedIn(to: source, with: credentials)
        if replacesAnotherAccount {
            await stopWork(ofAccount: source)
            await forgetAccountData(of: source)
        }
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
        environment.settings.refusedSignIn(to: source).clear()
        accounts[source] = .signedOut
        await stopWork(ofAccount: source)
        if case .signedIn = account(for: source) {
            // Signed in again while the old work stopped: a full sync replaces what the old account listed.
            startFullSync(of: source)
            return
        }
        await forgetAccountData(of: source)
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

    /// The kept account is a new one: what its predecessor was refused no longer counts.
    private func markSignedIn(to source: LibrarySource, with credentials: Credentials) {
        environment.settings.refusedSignIn(to: source).clear()
        syncs[source]?.failure = ""
        accounts[source] = .signedIn(email: credentials.isApplicationKey ? nil : credentials.email)
    }

    /// Says from the start that Paizo refused the kept password, since nothing is asked of Paizo until it is replaced.
    func showRefusedSignIn() {
        guard hasAccount(.paizo), environment.settings.refusedSignIn(to: .paizo).isSet else { return }
        syncs[.paizo] = SyncProgress(
            source: .paizo, failure: PaizoError.keptPasswordRefused.localizedDescription
        )
    }

    /// True when `new` is a Paizo account with another email than `kept`. An application key can't tell: a new key
    /// is usually the same DriveThruRPG account's, so it keeps the titles.
    private func isAnotherAccount(_ new: Credentials, than kept: Credentials?) -> Bool {
        guard let kept, kept.isComplete, !kept.isApplicationKey, !new.isApplicationKey else { return false }
        return Self.normalized(kept.email) != Self.normalized(new.email)
    }

    private static func normalized(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// True when no other source has an account: removing this one's leaves nothing of the accounts on the device.
    private func isOnlyAccount(_ source: LibrarySource) -> Bool {
        !LibrarySource.allCases.contains { $0 != source && hasAccount($0) }
    }

    /// Stops the work of the source's account: everything that talks to the stores when it is the only account.
    private func stopWork(ofAccount source: LibrarySource) async {
        if isOnlyAccount(source) {
            await stopAccountWork()
        } else {
            await stopWork(of: source)
        }
    }

    /// Forgets what the source's account listed: its entitlements, or the whole library when it is the only
    /// account, and what the source keeps beside them. The next sync of the source is a full one.
    private func forgetAccountData(of source: LibrarySource) async {
        await providers[source]?.forgetLibrary()
        if isOnlyAccount(source) {
            forgetLibrary()
        } else {
            forgetEntitlements(of: source)
        }
        // Only now: a sync that ran to its end while being stopped has marked itself complete.
        environment.settings.forgetFullSync(for: source)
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
