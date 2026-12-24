import ScrollkeeperFiles
import ScrollkeeperKit
import SwiftUI

/// Says what went to the Trash. After Delete it goes away by itself; about files of the user's it stays until closed.
struct TrashNoticeRow: View {
    @Environment(LibraryStore.self) private var store
    let notice: TrashNotice

    var body: some View {
        HStack(spacing: 10) {
            Label(notice.text, systemImage: "trash")
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Close", systemImage: "xmark.circle.fill") { store.dismiss(notice) }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close this message")
        }
        .font(.callout)
        .task {
            guard notice.reason == .deleted, (try? await Task.sleep(for: .seconds(15))) != nil else { return }
            store.dismiss(notice)
        }
    }
}

/// Asks before a download that can't go to the Trash, as on some network drives, is deleted for good (#187), and says
/// so when it couldn't be deleted at all (#195).
struct UndeletedDownloadAlerts: ViewModifier {
    @Environment(LibraryStore.self) private var store
    /// False where another view shows the alerts, as in `UnreadableFilesAlert`.
    let isActive: Bool

    func body(content: Content) -> some View {
        content
            .alert("This Download Can't Go to the Trash", isPresented: isShown(asking: true),
                   presenting: store.undeletedDownload) { left in
                Button("Cancel", role: .cancel) { store.undeletedDownload = nil }
                    .keyboardShortcut(.defaultAction)
                Button("Delete for Good", role: .destructive) { store.deleteDownloadForGood(left.target) }
            } message: { left in
                Text(left.failure.message)
            }
            .alert("The Download Wasn't Deleted", isPresented: isShown(asking: false), presenting: failure) { _ in
                Button("OK", role: .cancel) { store.undeletedDownload = nil }
            } message: { failure in
                Text(failure.message)
            }
    }

    private var failure: DeletionFailure? { store.undeletedDownload?.failure }

    /// Closing one alert leaves the other's failure alone: Delete for Good can fail while the question closes.
    private func isShown(asking: Bool) -> Binding<Bool> {
        Binding(get: { isActive && failure?.canGoForGood == asking },
                set: { if !$0, isActive, failure?.canGoForGood == asking { store.undeletedDownload = nil } })
    }
}
