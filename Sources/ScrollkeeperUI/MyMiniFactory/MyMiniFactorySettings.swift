import ScrollkeeperKit
import SwiftUI

/// MyMiniFactory in Settings: opens the browser the user downloads in, and removes the store (library-manager 18).
struct MyMiniFactorySettings: View {
    @Environment(LibraryStore.self) private var store
    @Environment(MyMiniFactoryBrowserModel.self) private var browser
    @State private var isConfirmingRemoval = false
    #if os(macOS)
    @Environment(\.dismissWindow) private var dismissWindow
    #endif

    private var account: AccountState { store.account(for: .myMiniFactory) }

    var body: some View {
        Section {
            if store.isDemo {
                Text("Leave the demo library to add MyMiniFactory.")
                    .foregroundStyle(.secondary)
            } else {
                HStack {
                    status
                    Spacer()
                    if account != .signedOut {
                        Button("Remove", role: .destructive) { isConfirmingRemoval = true }
                            .buttonStyle(.borderless)
                    }
                    openButton
                }
            }
        } header: {
            Text("MyMiniFactory")
        } footer: {
            Text("""
            MyMiniFactory doesn't let apps list your purchases, so you download them yourself, in MyMiniFactory's \
            own website inside Scrollkeeper. Scrollkeeper keeps the PDFs of each download in your library and \
            leaves the rest. You sign in on MyMiniFactory's page; Scrollkeeper never sees your password, and \
            the browser keeps the sign-in on this device.
            """)
            .foregroundStyle(.secondary)
        }
        .confirmationDialog("Remove MyMiniFactory?", isPresented: $isConfirmingRemoval) {
            Button("Remove", role: .destructive, action: remove)
        } message: {
            Text("""
            The browser is signed out and your MyMiniFactory titles are removed from this device; the covers and \
            summaries go too when no other account is left. The PDFs you downloaded stay.
            """)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch account {
        case .signedOut:
            Label("Not added", systemImage: "person.crop.circle.badge.xmark")
                .foregroundStyle(.secondary)
        case .verifying:
            ProgressView().controlSize(.small)
        case .signedIn:
            Label("Added", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case let .failed(message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// On the iPad, Settings is a sheet already, so the browser opens inside it.
    @ViewBuilder
    private var openButton: some View {
        #if os(macOS)
        OpenMyMiniFactoryButton(title: "Open MyMiniFactory", onOpen: add)
            .buttonStyle(.borderedProminent)
        #else
        NavigationLink("Open MyMiniFactory") {
            MyMiniFactoryBrowser().onAppear(perform: add)
        }
        #endif
    }

    private func add() {
        guard account == .signedOut else { return }
        Task { await store.addMyMiniFactory() }
    }

    /// Removing ends the visit: the Mac's browser window closes, and the browser is left blank.
    private func remove() {
        #if os(macOS)
        dismissWindow(id: MyMiniFactoryBrowser.windowID)
        #endif
        Task {
            await store.signOut(from: .myMiniFactory)
            await browser.forgetWebsiteData()
        }
    }
}
