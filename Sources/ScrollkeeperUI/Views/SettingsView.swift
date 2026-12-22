import ScrollkeeperKit
import SwiftUI
import TablesideAccounts
import TablesideShared

#if os(macOS)
import AppKit
#endif

/// The settings: on the Mac a tabbed window with the accounts, downloads and About; on iPad and iPhone a sheet with
/// downloads and About, the accounts being a sheet of their own (`AccountsSheet`).
struct SettingsView: View {
    var body: some View {
        #if os(macOS)
        TabView {
            AccountsSettingsTab { StoreAccountSections() }
            Form { DownloadSettings() }
                .formStyle(.grouped)
                .tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
            Form {
                AboutView()
                AcknowledgmentsView()
            }
                .formStyle(.grouped)
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 520)
        #else
        Form {
            DownloadSettings()
            AboutView()
            AcknowledgmentsView()
        }
        #endif
    }
}

private struct DownloadSettings: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        Section {
            #if os(macOS)
            LabeledContent("Folder") {
                // The shared folder reads as Scrollkeeper, not as a path into the App Group; the path is in the
                // help tag.
                let name = FolderName(url: store.downloadDirectory)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(name.title)
                    Text(name.location).font(.caption).foregroundStyle(.secondary)
                }
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .help(store.downloadDirectory.path(percentEncoded: false))
            }
            HStack {
                Spacer()
                Button("Show in Finder") { showFolder() }
                Button("Use Default") { store.resetDownloadDirectory() }
                Button("Choose…") { chooseFolder() }
            }
            #else
            LabeledContent("Folder", value: "Shared with the Tableside Toolkit apps")
            #endif
        } header: {
            Text("Downloaded Files")
        } footer: {
            Text(footer)
                .foregroundStyle(.secondary)
        }
        Section {
            LabeledContent("Last checked", value: lastUpdateCheck)
        } header: {
            Text("Updated Files")
        } footer: {
            Text("""
            Scrollkeeper asks Paizo whether a downloaded file has been updated when you open its title, \
            and for a few others each day; DriveThruRPG says so with every sync. An updated file is marked so you \
            can download it again.
            """)
            .foregroundStyle(.secondary)
        }
    }

    private var lastUpdateCheck: String {
        store.lastUpdateCheck?.formatted(date: .abbreviated, time: .shortened) ?? "Never"
    }

    private var footer: String {
        #if os(macOS)
        "Files already downloaded stay where they are; move them yourself if you change the folder."
        #else
        """
        Downloads are kept on this \(UIDevice.current.model), where Field Guide and Turnkeeper find them. To put \
        a copy in the Files app, use Share and choose Save to Files.
        """
        #endif
    }

    #if os(macOS)
    private func showFolder() {
        try? FileManager.default.createDirectory(at: store.downloadDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.downloadDirectory)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.directoryURL = store.downloadDirectory
        if panel.runModal() == .OK, let url = panel.url {
            store.setDownloadDirectory(url)
        }
    }
    #endif
}
