import ScrollkeeperFiles
import ScrollkeeperKit
import SwiftUI

/// Says once that an earlier account's downloads are still there, and offers to remove them (#185). The offer itself
/// stays under Accounts.
struct FormerFilesRow: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        NoticeLayout {
            Label("An earlier account left \(store.formerFiles.summary) on this device.", systemImage: "internaldrive")
                .fixedSize(horizontal: false, vertical: true)
        } buttons: {
            RemoveFormerFilesButton()
            Button("Keep") { store.tellsOfFormerFiles = false }
        }
        .controlSize(.small)
        .font(.callout)
    }
}

/// A notice beside the titles with its buttons at the end, or below it when the text is very large. The text grows
/// only so far, since the titles need the room.
struct NoticeLayout<Notice: View, Buttons: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let notice: Notice
    @ViewBuilder let buttons: Buttons

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    notice
                    HStack(spacing: 24) { buttons }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 10) {
                    notice
                    Spacer()
                    buttons
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// The same offer among the accounts, for as long as there is something to remove.
struct FormerFilesSection: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        Section {
            RemoveFormerFilesButton()
        } header: {
            Text("Files of an Earlier Account")
        } footer: {
            Text("""
            Still on this device, from an account that was signed in before: \(store.formerFiles.summary). Your \
            library doesn't have these titles.
            """)
        }
    }
}

/// Removes the offered files after a question that says how many and how large.
private struct RemoveFormerFilesButton: View {
    @Environment(LibraryStore.self) private var store
    @State private var isAsked = false
    @State private var isWorking = false
    @State private var problem: String?

    var body: some View {
        Button("Remove Files…", role: .destructive, action: ask)
            .disabled(isWorking)
            .alert("Remove \(store.formerFiles.summary)?", isPresented: $isAsked) {
                Button("Cancel", role: .cancel) { isAsked = false }
                    .keyboardShortcut(.defaultAction)
                Button("Remove", role: .destructive, action: remove)
            } message: {
                Text(store.removalNote + " " + LibraryStore.unavailableNote)
            }
            .alert("Not Everything Was Removed", isPresented: hasProblem) {
                Button("OK", role: .cancel) { problem = nil }
            } message: {
                Text(problem ?? "")
            }
    }

    private var hasProblem: Binding<Bool> {
        Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
    }

    /// Counts again first: the user may have removed some of the files. With none left, the offer just goes.
    private func ask() {
        Task {
            await store.refreshFormerFiles()
            isAsked = !store.formerFiles.isEmpty
        }
    }

    private func remove() {
        isWorking = true
        Task {
            do {
                try await store.removeFormerFiles()
            } catch {
                problem = error.localizedDescription
            }
            isWorking = false
        }
    }
}

extension LibraryStore {
    static let unavailableNote = "Some of these may no longer be available from the store."

    /// Where removed downloads go.
    var removalNote: String {
        deletesToTrash
            ? "They move to the Trash."
            : "Removed files are deleted for good, with any notes you made in them."
    }
}
