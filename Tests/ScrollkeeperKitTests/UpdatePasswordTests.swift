import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// Signing in again while signed in (the account settings' Update Password…): the new password is checked on its
/// own, and a refused one leaves the account as it was.
@MainActor
@Suite struct UpdatePasswordTests {
    private let harness = StoreHarness()

    @Test func wrongNewPasswordLeavesTheAccountSignedInWithTheOldOne() async {
        let store = await harness.makeSyncedStore()

        await #expect(throws: SignInFailure(PaizoError.signInRejected)) {
            try await store.signIn(to: .paizo, with: Credentials(email: FakePaizo.account.email, password: "wrong"))
        }

        #expect(store.account == .signedIn(email: FakePaizo.account.email))
        #expect(harness.credentials.load() == FakePaizo.account)
    }

    @Test func acceptedPasswordIsCheckedThenSignsTheWorkingSessionIn() async throws {
        let store = await harness.makeSyncedStore()
        let before = harness.paizo.http.count(of: "action=check_login")

        try await store.signIn(to: .paizo, with: FakePaizo.account)

        #expect(harness.paizo.http.count(of: "action=check_login") == before + 2)
        #expect(store.account == .signedIn(email: FakePaizo.account.email))
    }

    @Test func paizoChecksASignInThroughAClientOfItsOwn() async throws {
        let working = FakePaizo()
        let checking = FakePaizo()
        checking.installSignIn()
        let checkingHTTP = checking.http
        let provider = PaizoProvider(
            http: working.http, credentials: MemoryCredentialStore(FakePaizo.account), checkingHTTP: { checkingHTTP }
        )

        try await provider.checkSignIn(with: FakePaizo.account)

        #expect(checking.http.count(of: "action=check_login") == 1)
        #expect(working.http.requests.isEmpty)
    }

    @Test func driveThruRPGKeyIsCheckedWithoutReplacingTheKeptOne() async {
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
        harness.otherProviders[.driveThruRPG] = FakeProvider(library: [])
        let store = await harness.makeSyncedStore()

        await #expect(throws: SignInFailure(PaizoError.signInRejected)) {
            try await store.signIn(to: .driveThruRPG, with: .applicationKey("WRONG"))
        }

        #expect(store.account(for: .driveThruRPG) == .signedIn(email: nil))
        #expect(harness.otherCredentials[.driveThruRPG]?.load() == .applicationKey(FakeProvider.acceptedKey))
    }

    @Test func credentialsThatCannotBeKeptAreNotUsed() async {
        let store = makeStore(keepingIn: FailingCredentialStore())
        await store.start()

        await #expect(throws: SignInFailure.self) {
            try await store.signIn(to: .paizo, with: FakePaizo.account)
        }

        #expect(store.account == .signedOut)
    }

    @Test func signOutThatCannotRemoveTheAccountKeepsIt() async {
        let store = makeStore(keepingIn: FailingCredentialStore())
        await store.start()
        store.accounts[.paizo] = .signedIn(email: FakePaizo.account.email)

        await #expect(throws: FailingCredentialStore.Failure.self) {
            try await store.signOut(from: .paizo)
        }

        #expect(store.account == .signedIn(email: FakePaizo.account.email))
    }

    /// A store whose Paizo account is kept in `credentials`.
    private func makeStore(keepingIn credentials: CredentialStore) -> LibraryStore {
        var environment = harness.environment
        environment.passwords[.paizo] = .forgetful(credentials)
        return LibraryStore(environment: environment, providers: LibraryStore.providers(for: environment))
    }
}

/// A Keychain that refuses to keep or remove anything.
private struct FailingCredentialStore: CredentialStore {
    struct Failure: Error {}

    func load() -> Credentials? { nil }
    func save(_ credentials: Credentials) throws { throw Failure() }
    func delete() throws { throw Failure() }
}
