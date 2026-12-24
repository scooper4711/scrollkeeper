import ScrollkeeperKit
import SwiftUI
import TablesideAccounts

/// The library's accounts, one section each: the content of the Mac's Accounts settings tab and of the Accounts
/// sheet on iPad and iPhone. MyMiniFactory is left out while it is parked.
struct StoreAccountSections: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        AccountSection(provider: StoreAccount.paizoLibrary(store))
        AccountSection(provider: StoreAccount.driveThruRPG(store))
        if !store.formerFiles.isEmpty { FormerFilesSection() }
        // The demo has nothing of the user's to remove.
        if !store.isDemo { RemoveLibrarySection() }
    }
}
