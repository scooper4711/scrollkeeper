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

/// Asks before a download that can't go to the Trash, as on some network drives, is deleted for good (#187).
struct DeleteForGoodAlert: ViewModifier {
    @Environment(LibraryStore.self) private var store

    func body(content: Content) -> some View {
        content.alert("This Download Can't Go to the Trash", isPresented: isShown,
                      presenting: store.downloadToDeleteForGood) { target in
            Button("Cancel", role: .cancel) { store.downloadToDeleteForGood = nil }
                .keyboardShortcut(.defaultAction)
            Button("Delete for Good", role: .destructive) { store.deleteDownloadForGood(target) }
        } message: { target in
            Text("""
            The disk it is on may have no Trash. Deleting “\(target.remote.displayName)” for good also deletes any \
            files of your own in its folder, and you can't undo it.
            """)
        }
    }

    private var isShown: Binding<Bool> {
        Binding(get: { store.downloadToDeleteForGood != nil },
                set: { if !$0 { store.downloadToDeleteForGood = nil } })
    }
}
