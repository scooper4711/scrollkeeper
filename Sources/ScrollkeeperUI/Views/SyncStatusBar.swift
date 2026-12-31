import ScrollkeeperKit
import SwiftUI

/// Progress of each store's sync, or why it failed, progress of the artwork fetch, what went to the Trash and what an
/// earlier account left, shown along the bottom of the window.
struct SyncStatusBar: View {
    @Environment(LibraryStore.self) private var store
    let openAccounts: () -> Void

    var body: some View {
        if !store.visibleSyncs.isEmpty || store.artwork.isRunning || !store.trashNotices.isEmpty || tellsOfFormerFiles {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(SyncRow.rows(for: store.visibleSyncs.map(\.progress))) { row in
                    if row.progress.isRunning {
                        catalogProgress(row.progress)
                    } else {
                        failure(in: row)
                    }
                }
                if store.artwork.isRunning {
                    artworkProgress
                }
                ForEach(store.trashNotices) { notice in
                    TrashNoticeRow(notice: notice)
                }
                if tellsOfFormerFiles {
                    FormerFilesRow()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private var tellsOfFormerFiles: Bool { store.tellsOfFormerFiles && !store.formerFiles.isEmpty }

    private func failure(in row: SyncRow) -> some View {
        NoticeLayout {
            Label(row.progress.failure, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
                .font(.callout)
        } buttons: {
            if row.progress.canTryAgain {
                Button("Try Again") { row.sources.forEach(store.tryAgain) }
                    .accessibilityLabel(row.tryAgainLabel)
            }
            if row.progress.leadsToAccounts {
                AccountsButton(openAccounts: openAccounts)
            }
        }
    }

    private func catalogProgress(_ sync: SyncProgress) -> some View {
        HStack(spacing: 10) {
            if sync.isRefresh {
                ProgressView()
                    .controlSize(.small)
                Text(sync.refreshStatus)
            } else if sync.total > 0 {
                ProgressView(value: sync.fraction)
                    .frame(maxWidth: 260)
                Text("Loading your \(sync.source.label) library: \(sync.fetched) of \(sync.total) downloads listed")
            } else {
                ProgressView()
                    .controlSize(.small)
                Text(sync.listingStatus)
            }
            Spacer()
            Button("Stop") { store.cancelSync() }
                .controlSize(.small)
        }
        .font(.callout)
    }

    private var artworkProgress: some View {
        HStack(spacing: 10) {
            ProgressView(value: store.artwork.fraction)
                .frame(maxWidth: 260)
            Text("Artwork and summaries: \(store.artwork.done) of \(store.artwork.total) titles")
            Spacer()
        }
        .font(.callout)
    }
}
