import Foundation
import TablesideAccounts

extension LibraryStore {
    /// Checks the account with the source in a session of its own, keeps it, signs the source's working session
    /// in with it and starts a full sync when the source's list isn't known to the end. When the list is another
    /// account's, it goes first (`replaceList(of:)`); downloaded files always stay. Throws `SignInFailure` with the
    /// reason when the source refuses the account or it can't be kept, and `CancellationError` when the task was
    /// canceled before it was kept; either way the account and the list stay as they were.
    public func signIn(to source: LibrarySource, with credentials: Credentials) async throws {
        guard credentials.isComplete else {
            throw SignInFailure(message: source == .paizo
                ? "Enter both the email address and the password of your Paizo Library account."
                : "Enter the \(source.secretName) from your \(source.label) account.")
        }
        guard let provider = providers[source] else {
            throw SignInFailure(SourceUnavailableError(operation: "Signing in", store: source.label))
        }
        await waitUntilLoaded()
        try Task.checkCancellation()
        do {
            try await provider.checkSignIn(with: credentials)
        } catch {
            throw Task.isCancelled ? CancellationError() : SignInFailure(error, from: source)
        }
        try Task.checkCancellation()
        if credentials.isApplicationKey {
            // It may be another account's. Before the key is kept: an app that ends in between would take the old key's
            // list for complete.
            await requireFullSync(of: source)
        }
        try await keep(credentials, for: source)
        if !isListOfItsAccount(source) {
            await replaceList(of: source)
        }
        // The working session may still hold the old account's. Failing here is harmless: the sync signs in
        // again with the account just kept.
        try? await provider.signIn(with: credentials)
        if !environment.settings.hasCompletedFullSync(for: source) {
            startFullSync(of: source)
        }
    }

    /// Keeps an account the source accepted and shows it as signed in. The list gets its owner first, so that an app
    /// that ends right after this knows whether the list is the new account's.
    private func keep(_ credentials: Credentials, for source: LibrarySource) async throws {
        do {
            try await prepareChange(of: source, to: credentials.email)
            try markOwner(of: source)
            try await environment.password(of: source).keep(credentials)
        } catch {
            throw SignInFailure(error, from: source)
        }
        syncs[source]?.failure = ""
        accounts[source] = .signedIn(email: credentials.isApplicationKey ? nil : credentials.email)
    }

    /// Forgets the source's account: its stored credentials and its session. The list, the covers and the downloaded
    /// files stay, so that signing out and in again costs nothing (#185); nothing more is asked of the source. The
    /// next sign-in starts a full sync, behind the list when it is the same account's.
    /// Throws when the stored credentials can't be removed; the account then stays as it is.
    public func signOut(from source: LibrarySource = .paizo) async throws {
        await waitUntilLoaded()
        try Task.checkCancellation()
        // Without an owner the list would go at the next sign-in, whoever that is.
        try? markOwner(of: source)
        try await environment.password(of: source).forget()
        accounts[source] = .signedOut
        await stopWork(ofAccount: source)
        if case .signedIn = account(for: source) {
            // Signed in again while the old work stopped: a full sync brings the list up to date.
            startFullSync(of: source)
            return
        }
        // Only now: a sync that ran to its end while being stopped has marked itself complete.
        environment.settings.forgetFullSync(for: source)
        syncs[source] = nil
        forgetSignedOutLookups()
        if !showsSourceFilter {
            query.clearSource()
        }
        await providers[source]?.endSession()
        await refreshFormerFiles()
    }

    /// The email of the stored Paizo account, or an empty string.
    public var storedEmail: String {
        environment.password(of: .paizo).email ?? ""
    }

    /// Makes the source's next sync a full one, after stopping the one that runs.
    private func requireFullSync(of source: LibrarySource) async {
        syncTasks[source]?.cancel()
        await syncTasks[source]?.value
        environment.settings.forgetFullSync(for: source)
    }

    /// Takes each stored account as signed in; it is checked when it is next used.
    func restoreAccounts() {
        for source in LibrarySource.allCases where providers[source] != nil {
            let kept = environment.keptAccount(of: source)
            if kept != .signedOut {
                accounts[source] = kept
            }
        }
    }

    /// Says from the start which sources refused what is kept for them, since they are asked nothing until it is
    /// replaced.
    func showRefusedSignIns() {
        for source in LibrarySource.allCases where environment.password(of: source).isRefused {
            var progress = SyncProgress(source: source)
            progress.stop(for: source == .paizo ? PaizoError.keptPasswordRefused : DriveThruError.keptKeyRefused)
            syncs[source] = progress
        }
    }

    /// True when no other source has an account: removing this one's leaves nothing of the accounts on the device.
    private func isOnlyAccount(_ source: LibrarySource) -> Bool {
        !LibrarySource.allCases.contains { $0 != source && hasAccount($0) }
    }

    /// Stops the work of the source's account: everything that talks to the stores when it is the only account.
    func stopWork(ofAccount source: LibrarySource) async {
        if isOnlyAccount(source) {
            await stopAccountWork()
        } else {
            await stopWork(of: source)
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
    /// when another source's is replaced.
    func hasAccount(_ source: LibrarySource) -> Bool {
        if case .signedIn = account(for: source) {
            return true
        }
        return environment.keptAccount(of: source) != .signedOut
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
}

/// Why a sign-in failed, in the words the library shows for the error.
public struct SignInFailure: Error, LocalizedError, Equatable {
    public let message: String

    init(_ error: Error, from source: LibrarySource = .paizo) {
        message = FailureMessage.text(for: error, from: source)
    }

    init(message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}
