import ScrollkeeperFiles
import ScrollkeeperKit
import SwiftUI

/// Says once that an earlier account's downloads are still there, and offers to remove them (#185). The offer itself
/// stays under Accounts.
struct FormerFilesRow: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        HStack(spacing: 10) {
            Label("An earlier account left \(store.formerFiles.summary) on this device.", systemImage: "internaldrive")
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            RemoveFormerFilesButton()
            Button("Keep") { store.tellsOfFormerFiles = false }
        }
        .controlSize(.small)
        .font(.callout)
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
        Button("Remove Files…", role: .destructive) { isAsked = true }
            .disabled(isWorking)
            .alert("Remove \(store.formerFiles.summary)?", isPresented: $isAsked) {
                Button("Cancel", role: .cancel) {}
                    .keyboardShortcut(.defaultAction)
                Button("Remove", role: .destructive, action: remove)
            } message: {
                Text(store.removalNote + " " + LibraryStore.unavailableNote)
            }
            .alert("Not Everything Was Removed", isPresented: hasProblem) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(problem ?? "")
            }
    }

    private var hasProblem: Binding<Bool> {
        Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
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
        deletesToTrash ? "They move to the Trash." : "They are deleted from this device."
    }
}
