import ScrollkeeperKit
import SwiftUI
import TablesideAccounts

/// The library's accounts, one section each: the content of the Mac's Accounts settings tab and of the Accounts
/// sheet on iPad and iPhone. MyMiniFactory is left out while it is parked. In the demo there is only the way out of it:
/// its made-up accounts looked like the user's own, and took a real password as if it signed them in (#186).
struct StoreAccountSections: View {
    @Environment(LibraryStore.self) private var store

    /// Keeps the demo's made-up accounts on show, for the UI test of signing out.
    private static let demoAccountsArgument = "-demoAccounts"

    var body: some View {
        if store.isDemo, !ProcessInfo.processInfo.arguments.contains(Self.demoAccountsArgument) {
            LeaveDemoSection()
        } else {
            accounts
        }
    }

    @ViewBuilder private var accounts: some View {
        AccountSection(provider: StoreAccount.paizoLibrary(store))
        AccountSection(provider: StoreAccount.driveThruRPG(store))
        if !store.formerFiles.isEmpty { FormerFilesSection() }
        // The demo has nothing of the user's to remove.
        if !store.isDemo { RemoveLibrarySection() }
    }
}

/// What Accounts says in the demo library. Leaving it shows the user's own accounts in the same place.
private struct LeaveDemoSection: View {
    @Environment(LibrarySession.self) private var session

    var body: some View {
        Section {
            Text("This is the demo library. To use your own accounts, leave the demo first.")
            Button("Leave Demo", action: session.leaveDemo)
        }
    }
}
