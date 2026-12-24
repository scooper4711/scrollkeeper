import ScrollkeeperFiles
import ScrollkeeperKit
import SwiftUI

/// Remove Library from This Device, for giving the device away (#185).
struct RemoveLibrarySection: View {
    @State private var isShown = false

    var body: some View {
        Section {
            Button("Remove Library from This Device…", role: .destructive) { isShown = true }
                .sheet(isPresented: $isShown) { RemoveLibrarySheet() }
        }
    }
}

/// Asks what else goes. Neither box is on to begin with: what isn't chosen stays.
private struct RemoveLibrarySheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var also = AlsoRemoved()
    @State private var downloads: [DownloadedFile] = []
    @State private var isWorking = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("""
                    Your accounts, the list of your titles and their covers are removed. What you own at the stores \
                    isn't affected. To remove more, choose it here:
                    """)
                    Toggle("My tags, and the types and games I chose", isOn: $also.userData)
                    if !downloads.isEmpty {
                        Toggle("Downloaded files: \(downloads.summary)", isOn: $also.downloads)
                    }
                } footer: {
                    if !downloads.isEmpty { Text(filesNote) }
                }
                #if os(macOS)
                if also.userData, !also.downloads, !downloads.isEmpty {
                    Text("Finder tags on the files you keep stay with the files.")
                }
                #endif
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            .formStyle(.grouped)
            .disabled(isWorking)
            .navigationTitle("Remove Library")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .disabled(isWorking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(also.downloads ? "Remove Library and Files" : "Remove Library", role: .destructive,
                           action: remove)
                        .disabled(isWorking)
                }
            }
        }
        #if os(macOS)
        .frame(width: 460, height: 320)
        #endif
        .interactiveDismissDisabled(isWorking)
        .task { downloads = await store.allDownloads() }
    }

    private var filesNote: String {
        guard store.deletesToTrash else {
            return "Removed files are deleted for good. " + LibraryStore.unavailableNote
        }
        return LibraryStore.unavailableNote + " The files move to the Trash, with any file of your own in an "
            + "unpacked download's folder. Empty the Trash before you give this Mac away."
    }

    private func remove() {
        isWorking = true
        problem = nil
        Task {
            do {
                try await store.removeLibrary(also)
                dismiss()
            } catch {
                problem = error.localizedDescription
                downloads = await store.allDownloads()
            }
            isWorking = false
        }
    }
}
