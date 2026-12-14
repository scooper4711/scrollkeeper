import ScrollkeeperKit
import SwiftUI
import TablesideShared

#if os(macOS)
import AppKit
#endif

/// Account and download folder settings: a tabbed window on the Mac, one form on the iPad.
struct SettingsView: View {
    var body: some View {
        #if os(macOS)
        TabView {
            Form {
                AccountSettings()
                DriveThruAccountSettings()
                MyMiniFactorySettings()
            }
                .formStyle(.grouped)
                .tabItem { Label("Accounts", systemImage: "person.crop.circle") }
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
            AccountSettings()
            DriveThruAccountSettings()
            MyMiniFactorySettings()
            DownloadSettings()
            AboutView()
            AcknowledgmentsView()
        }
        #endif
    }
}

private struct AccountSettings: View {
    @Environment(LibraryStore.self) private var store
    @State private var email = ""
    @State private var password = ""
    @State private var isConfirmingRemoval = false

    var body: some View {
        Section {
            TextField("Email", text: $email)
                .textContentType(.username)
            #if !os(macOS)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            #endif
            SecureField("Password", text: $password)
                .textContentType(.password)
                .onSubmit(signIn)
        } header: {
            Text("Paizo Account")
        } footer: {
            Text("""
            The fields accept Password AutoFill from the Passwords app. The password is stored in your \
            Keychain and is only sent to store.paizo.com.
            """)
            .foregroundStyle(.secondary)
        }
        .onAppear { email = store.storedEmail }
        Section {
            HStack {
                status
                Spacer()
                if store.account != .signedOut {
                    Button("Remove Account", role: .destructive) { isConfirmingRemoval = true }
                        .buttonStyle(.borderless)
                }
                Button("Sign In", action: signIn)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(email.isEmpty || password.isEmpty || store.account == .verifying)
            }
        }
        .confirmationDialog("Remove your Paizo account?", isPresented: $isConfirmingRemoval) {
            Button("Remove Account", role: .destructive, action: removeAccount)
        } message: {
            Text("""
            Your email address and password and your Paizo titles are removed from this device; the covers and \
            summaries go too when no other account is left. Your tags, the types and games you chose, \
            and the files you downloaded stay.
            """)
        }
    }

    private var status: some View {
        AccountStatus(state: store.account, signedIn: { "Signed in as \($0)" })
    }

    private func signIn() {
        Task { await store.signIn(email: email, password: password) }
    }

    private func removeAccount() {
        password = ""
        Task { await store.signOut() }
    }
}

/// The DriveThruRPG account: an application key the user makes on DriveThruRPG, which needs no password.
private struct DriveThruAccountSettings: View {
    @Environment(LibraryStore.self) private var store
    @State private var key = ""
    @State private var isConfirmingRemoval = false

    private var account: AccountState { store.account(for: .driveThruRPG) }

    var body: some View {
        Section {
            SecureField("Application Key", text: $key)
                .onSubmit(signIn)
            Link("Make a Key on DriveThruRPG", destination: Self.keysURL)
        } header: {
            Text("DriveThruRPG Account")
        } footer: {
            Text("""
            Make an application key in your DriveThruRPG account settings, and paste it here. The \
            key is stored in your Keychain and is only sent to api.drivethrurpg.com. Scrollkeeper looks up the \
            names of Paizo's books in the Paizo store, so they are sorted as when bought from Paizo.
            """)
            .foregroundStyle(.secondary)
        }
        Section {
            HStack {
                AccountStatus(state: account, signedIn: { _ in "Signed in with an application key" })
                Spacer()
                if account != .signedOut {
                    Button("Remove Account", role: .destructive) { isConfirmingRemoval = true }
                        .buttonStyle(.borderless)
                }
                Button("Sign In", action: signIn)
                    .buttonStyle(.borderedProminent)
                    .disabled(key.isEmpty || account == .verifying)
            }
        }
        .confirmationDialog("Remove your DriveThruRPG account?", isPresented: $isConfirmingRemoval) {
            Button("Remove Account", role: .destructive, action: removeAccount)
        } message: {
            Text("""
            Your application key and your DriveThruRPG titles are removed from this device; the covers and \
            summaries go too when no other account is left. Your tags, the types and games you chose, \
            and the files you downloaded stay.
            """)
        }
    }

    /// The account settings page, where application keys are made.
    private static let keysURL = URL(string: "https://www.drivethrurpg.com/en/account/settings") ?? URL(filePath: "/")

    private func signIn() {
        let entered = key
        key = ""
        Task { await store.signIn(applicationKey: entered) }
    }

    private func removeAccount() {
        Task { await store.signOut(from: .driveThruRPG) }
    }
}

/// How an account stands, as a label: signed in, being checked, failed, or not set up.
private struct AccountStatus: View {
    let state: AccountState
    /// The text for a signed-in account, given its account name.
    let signedIn: (String) -> String

    var body: some View {
        switch state {
        case .signedOut:
            Label("Not signed in", systemImage: "person.crop.circle.badge.xmark")
                .foregroundStyle(.secondary)
        case .verifying:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Signing in…")
            }
        case let .signedIn(name):
            Label(signedIn(name), systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case let .failed(message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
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
