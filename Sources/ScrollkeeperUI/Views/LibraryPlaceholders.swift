import ScrollkeeperKit
import SwiftUI

/// Shown when the search and filters match nothing. With filters set, it offers to clear them.
struct NoResultsView: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        if store.query.hasFilters {
            ContentUnavailableView {
                Label("No Results", systemImage: "magnifyingglass")
            } description: {
                Text(filteredDescription)
            } actions: {
                Button("Clear the Current Filters") { store.query.clearFilters() }
            }
        } else {
            ContentUnavailableView.search(text: store.query.searchText)
        }
    }

    private var filteredDescription: String {
        let search = store.query.searchText.trimmingCharacters(in: .whitespaces)
        return search.isEmpty
            ? "No titles match the current filters."
            : "Check the spelling or try a new search, or clear the current filters."
    }
}

/// Why the library lists no titles.
enum EmptyLibraryReason: Equatable {
    /// The app has just started and is still reading the library and the accounts, so it can't say more yet (#225).
    case opening
    case noAccount
    case firstSync
    case noTitles

    @MainActor init(of store: LibraryStore) {
        if !store.isLoaded {
            self = .opening
        } else if !store.hasAnyAccount {
            self = .noAccount
        } else {
            self = store.isSyncing ? .firstSync : .noTitles
        }
    }
}

/// Shown while there is no catalog.
struct EmptyLibraryView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(LibrarySession.self) private var session
    /// Opens the Accounts sheet on iPad and iPhone; the Mac has the accounts in Settings.
    let openAccounts: () -> Void

    var body: some View {
        switch EmptyLibraryReason(of: store) {
        case .opening:
            ContentUnavailableView("Opening Your Library", systemImage: "books.vertical")
        case .noAccount:
            ContentUnavailableView {
                Label("No Account", systemImage: "person.crop.circle.badge.questionmark")
            } description: {
                Text("Sign in to your Paizo Library account or add your DriveThruRPG application key to load "
                     + "your library, or try Scrollkeeper with a demo library of sample titles and files, which "
                     + "the other Tableside Toolkit apps can use too.")
            } actions: {
                #if os(macOS)
                SettingsLink { Text("Open Settings…") }
                #else
                Button("Accounts…", action: openAccounts)
                #endif
                Button("Try the Demo Library", action: session.startDemo)
            }
        case .firstSync:
            ContentUnavailableView {
                Label("Loading Your Library", systemImage: "books.vertical")
            } description: {
                Text("Listing everything you own takes a few minutes. Titles appear here as they arrive.")
            }
        case .noTitles:
            ContentUnavailableView {
                Label("No Titles", systemImage: "books.vertical")
            } description: {
                Text(store.visibleSyncs.first?.progress.failure ?? "Your library is empty.")
            } actions: {
                Button("Load Library") { store.startFullSync() }
            }
        }
    }
}

/// Leads to the accounts: the sheet `openAccounts` shows on iPad and iPhone, Settings on the Mac.
struct AccountsButton: View {
    let openAccounts: () -> Void

    var body: some View {
        #if os(macOS)
        SettingsLink { Text("Accounts…") }
        #else
        Button("Accounts…", action: openAccounts)
        #endif
    }
}

/// Across the top of the library while it lists titles of a store nobody is signed in to (#185).
struct SignedOutBanner: View {
    @Environment(LibraryStore.self) private var store
    let openAccounts: () -> Void

    var body: some View {
        let stores = store.signedOutSources.map(\.label)
        if !stores.isEmpty {
            NoticeLayout {
                Label("Signed out of \(stores.formatted(.list(type: .and))). Your downloaded files still open.",
                      systemImage: "person.crop.circle.badge.questionmark")
                    .font(.callout)
            } buttons: {
                AccountsButton(openAccounts: openAccounts)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }
}

/// Across the top of the library while the demo library is open: what it is, and the way back to signing in (#44).
struct DemoBanner: View {
    @Environment(LibrarySession.self) private var session

    var body: some View {
        if session.isDemo {
            HStack {
                Label("Demo library: sample titles with placeholder files.", systemImage: "sparkles")
                    .font(.callout)
                Spacer()
                Button("Leave Demo", action: session.leaveDemo)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.yellow.opacity(0.2))
        }
    }
}
