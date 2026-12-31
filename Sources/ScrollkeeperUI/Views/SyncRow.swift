import ScrollkeeperKit

/// One line of the status bar about the stores' syncs. Stores that failed for the same reason share it, such as when
/// the device is offline: the same words twice say no more than once, and cost the titles their room (#232).
struct SyncRow: Identifiable, Equatable {
    /// What the row shows. Of stores that share it, the first one's.
    let progress: SyncProgress
    /// The stores it speaks for, and that its Try Again asks.
    private(set) var sources: [LibrarySource]

    var id: LibrarySource { progress.source }

    /// What VoiceOver says for Try Again, since the button alone doesn't say which stores it asks.
    var tryAgainLabel: String { "Try Again, \(sources.map(\.label).joined(separator: " and "))" }

    /// The rows for `syncs`, in their order; a shared row stands where its first store does.
    static func rows(for syncs: [SyncProgress]) -> [SyncRow] {
        syncs.reduce(into: []) { rows, sync in
            if let shared = rows.firstIndex(where: { $0.canSpeak(for: sync) }) {
                rows[shared].sources.append(sync.source)
            } else {
                rows.append(SyncRow(progress: sync, sources: [sync.source]))
            }
        }
    }

    /// Only for the same words, and never for a failure that leads to Accounts: a refused password or key belongs to
    /// one store, and no press meant for another may send it again.
    private func canSpeak(for sync: SyncProgress) -> Bool {
        progress.isShareable && sync.isShareable && progress.failure == sync.failure
    }
}

private extension SyncProgress {
    var isShareable: Bool { !isRunning && !failure.isEmpty && canTryAgain && !leadsToAccounts }
}
