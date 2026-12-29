import Foundation

/// One store's sync, running or last run, as the status bar shows it.
public struct SyncProgress: Equatable, Sendable {
    /// The store being synced.
    public var source = LibrarySource.paizo
    public var isRunning = false
    public var fetched = 0
    public var total = 0
    /// Why the last sync stopped early; empty when it did not.
    public var failure = ""
    /// Whether only the user can help against the failure, under Accounts.
    public var leadsToAccounts = false
    /// Whether the failed sync can be started again as it is (`LibraryStore.tryAgain(_:)`).
    public var canTryAgain = false
    /// A refresh checks pages until one holds nothing new, so it can't tell how far it has to go.
    public var isRefresh = false
    public var pagesChecked = 0
    public var newDownloads = 0

    /// Ends the sync. An `error` other than being canceled is its failure.
    mutating func stop(for error: Error?) {
        isRunning = false
        let shown = error is CancellationError ? nil : error
        failure = shown.map { FailureMessage.text(for: $0, from: source) } ?? ""
        leadsToAccounts = shown.map(FailureMessage.leadsToAccounts) ?? false
        canTryAgain = shown.map(FailureMessage.isWorthAnotherTry) ?? false
    }

    public var fraction: Double { total > 0 ? min(1, Double(fetched) / Double(total)) : 0 }

    /// What a running refresh has done so far, for the status bar.
    public var refreshStatus: String {
        guard pagesChecked > 0 else { return "Checking \(source.label) for new titles…" }
        let found = newDownloads == 1 ? "1 new download" : "\(newDownloads) new downloads"
        return "Checking \(source.label) for new titles: \(pagesText) checked, \(found) so far…"
    }

    /// What a running full sync has done so far, when the store gives no total to show it against.
    public var listingStatus: String {
        guard pagesChecked > 0 else { return "Signing in and asking \(source.label) for your library…" }
        let listed = fetched == 1 ? "1 download" : "\(fetched) downloads"
        return "Loading your \(source.label) library: \(listed) listed, \(pagesText) read…"
    }

    private var pagesText: String { pagesChecked == 1 ? "1 page" : "\(pagesChecked) pages" }
}
