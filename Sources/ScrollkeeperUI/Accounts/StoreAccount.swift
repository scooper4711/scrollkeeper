import Foundation
import ScrollkeeperKit
import TablesideAccounts

/// One store's account as the shared account views show it: the Paizo Library (an email and a password) or
/// DriveThruRPG (an application key). It signs in and out through the library, which keeps the account.
@MainActor
final class StoreAccount: AccountProvider {
    let store: LibraryStore
    let source: LibrarySource
    let serviceName: String
    let kind: AccountKind
    let footnote: String?
    let signOutMessage: String

    private init(store: LibraryStore, source: LibrarySource, serviceName: String, kind: AccountKind,
                 footnote: String) {
        self.store = store
        self.source = source
        self.serviceName = serviceName
        self.kind = kind
        self.footnote = footnote
        signOutMessage = """
        Your \(source == .paizo ? "email address and password" : "application key") and your \(source.label) \
        titles are removed from this device; the covers and summaries go too when no other account is left. Your \
        tags, the types and games you chose, and the files you downloaded stay.
        """
    }

    /// Paizo's store, store.paizo.com: a sign-in of its own, apart from paizo.com's Organized Play pages.
    static func paizoLibrary(_ store: LibraryStore) -> StoreAccount {
        StoreAccount(
            store: store, source: .paizo, serviceName: "Paizo Library", kind: .emailAndPassword,
            footnote: """
            The fields accept Password AutoFill from the Passwords app. The password is kept in your Keychain \
            and is only sent to store.paizo.com.
            """
        )
    }

    /// DriveThruRPG, which signs in with an application key the user makes there.
    static func driveThruRPG(_ store: LibraryStore) -> StoreAccount {
        StoreAccount(
            store: store, source: .driveThruRPG, serviceName: "DriveThruRPG",
            kind: .key(name: "Application Key", link: AccountLink(title: "Make a Key on DriveThruRPG", url: keysURL)),
            footnote: """
            Make an application key in your DriveThruRPG account settings, and paste it here. The key is kept in \
            your Keychain and is only sent to api.drivethrurpg.com. Scrollkeeper looks up the names of Paizo's \
            books in the Paizo store, so they are sorted as when bought from Paizo.
            """
        )
    }

    var state: AccountState { store.account(for: source) }

    var suggestedEmail: String { source == .paizo ? store.storedEmail : "" }

    func signIn(_ credentials: Credentials) async throws {
        try await store.signIn(to: source, with: kept(credentials))
    }

    func signOut() async throws {
        try await store.signOut(from: source)
    }

    /// The credentials as the library keeps them: a key as an application key.
    private func kept(_ credentials: Credentials) -> Credentials {
        guard case .key = kind else { return credentials }
        return .applicationKey(credentials.password)
    }

    /// The account settings page, where application keys are made.
    private static let keysURL = URL(string: "https://www.drivethrurpg.com/en/account/settings") ?? URL(filePath: "/")
}
