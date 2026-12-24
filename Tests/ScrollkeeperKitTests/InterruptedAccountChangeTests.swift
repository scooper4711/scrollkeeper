import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// A change of Paizo account that is cut off or meets a full disk (#185): no account ever takes another one's list for
/// its own, and a list goes only once another account is kept.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct InterruptedAccountChangeTests {
    private let harness = StoreHarness()
    private let paizo: TwoCustomerPaizo
    private var data: URL { harness.environment.dataDirectory }
    private var ownersFile: URL { data.appending(path: LibraryOwners.fileName) }

    init() {
        paizo = TwoCustomerPaizo(http: harness.paizo.http)
    }

    @Test func aChangeCutOffAfterTheAccountWasKeptIsFinishedAtLaunch() async throws {
        _ = await harness.makeSyncedStore()
        try harness.credentials.save(TwoCustomerPaizo.second)

        let store = await harness.makeSyncedStore()

        #expect(store.items.map(\.id) == ["PZO2E"])
        #expect(storedOwner == LibraryOwners.owner(email: TwoCustomerPaizo.second.email))
    }

    @Test func finishingAtLaunchLeavesASignedOutStoresTitles() async throws {
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
        harness.otherProviders[.driveThruRPG] = FakeProvider(library: [FakeProvider.entitlement("Book", sku: "DT2")])
        try await harness.makeSyncedStore().signOut(from: .driveThruRPG)
        try harness.credentials.save(TwoCustomerPaizo.second)

        let store = await harness.makeSyncedStore()

        #expect(store.items.map(\.id).sorted() == ["DT2", "PZO2E"])
    }

    @Test func aReleasedVersionsListGetsItsAccountAndStays() async throws {
        _ = await harness.makeSyncedStore()
        try FileManager.default.removeItem(at: ownersFile)
        let pages = paizo.http.count(of: "customer-library")

        let store = await harness.makeSyncedStore()

        #expect(store.items.map(\.id) == ["PZO1E"])
        #expect(paizo.http.count(of: "customer-library") == pages)
        #expect(storedOwner == LibraryOwners.owner(email: TwoCustomerPaizo.first.email))
    }

    @Test func aListWithoutAnOwnerIsNeverTakenForTheNextAccounts() async throws {
        try await harness.makeSyncedStore().signOut(from: .paizo)
        try FileManager.default.removeItem(at: ownersFile)
        let store = await harness.makeSyncedStore()
        #expect(store.items.map(\.id) == ["PZO1E"], "signed out, nothing is forgotten")

        // As a sign-in does before it keeps the account, and then the app ends.
        try store.markOwner(of: .paizo)
        #expect(storedOwner == LibraryOwners.nobody)
        try harness.credentials.save(TwoCustomerPaizo.second)

        #expect(await harness.makeSyncedStore().items.map(\.id) == ["PZO2E"])
    }

    @Test func aSignInIsRefusedWhileTheListCannotGetAnOwner() async throws {
        try await harness.makeSyncedStore().signOut(from: .paizo)
        try blockOwnersFile()
        let store = await harness.makeSyncedStore()

        await #expect(throws: SignInFailure.self) {
            try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        }

        #expect(store.account == .signedOut && harness.credentials.load() == nil)
        #expect(store.items.map(\.id) == ["PZO1E"])
    }

    @Test func anAccountTheKeychainRefusesCostsNobodyTheList() async throws {
        _ = await harness.makeSyncedStore()
        var environment = harness.environment
        environment.paizoPassword = .forgetful(ReadOnlyCredentialStore(kept: TwoCustomerPaizo.first))
        let store = LibraryStore(environment: environment)
        await store.start()

        await #expect(throws: SignInFailure.self) {
            try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        }

        #expect(store.items.map(\.id) == ["PZO1E"])
        #expect(storedOwner == LibraryOwners.owner(email: TwoCustomerPaizo.first.email))
    }

    @Test func nothingIsListedUntilTheOwnerCanBeWritten() async throws {
        let store = await harness.makeSyncedStore()
        let firstOwner = try Data(contentsOf: ownersFile)
        try blockOwnersFile()
        let pages = paizo.http.count(of: "customer-library")

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        store.startRefresh()
        store.startFullSync()
        store.checkForFileUpdates()
        await store.waitUntilIdle()

        #expect(store.items.isEmpty)
        #expect(paizo.http.count(of: "customer-library") == pages)
        #expect(store.sync.failure == LibraryOwners.listNotReplaced)

        try FileManager.default.removeItem(at: ownersFile)
        try firstOwner.write(to: ownersFile)
        #expect(await harness.makeSyncedStore().items.map(\.id) == ["PZO2E"])
    }

    @Test(arguments: [true, false])
    func aListThatCannotBeDeletedIsNobodyElses(secondStays: Bool) async throws {
        let store = await harness.makeSyncedStore()
        try setWritable(false)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        #expect(store.items.isEmpty)
        #expect(store.sync.failure == LibraryOwners.listNotReplaced)
        try setWritable(true)

        let relaunched = await harness.makeSyncedStore()
        #expect(relaunched.items.map(\.id) == ["PZO2E"])
        guard !secondStays else { return }
        try await relaunched.signIn(to: .paizo, with: TwoCustomerPaizo.first)
        await relaunched.waitUntilIdle()

        #expect(relaunched.items.map(\.id) == ["PZO1E"])
    }

    @Test func aSignInCanceledWhileTheAppStartsEnds() async {
        let store = harness.makeStore()
        let signIn = Task { try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second) }
        signIn.cancel()

        await #expect(throws: CancellationError.self) { try await signIn.value }
        #expect(harness.credentials.load() == TwoCustomerPaizo.first)
    }

    private var storedOwner: String? { LibraryOwners(directory: data).owner(of: "paizo") }

    /// Puts a folder where the owners' file goes, so that it can't be written.
    private func blockOwnersFile() throws {
        try? FileManager.default.removeItem(at: ownersFile)
        try FileManager.default.createDirectory(at: ownersFile, withIntermediateDirectories: false)
    }

    private func setWritable(_ isWritable: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: isWritable ? 0o755 : 0o555], ofItemAtPath: data.path)
    }
}

/// A Keychain that has an account but refuses another.
private struct ReadOnlyCredentialStore: CredentialStore {
    struct Failure: Error {}
    let kept: Credentials

    func load() -> Credentials? { kept }
    func save(_ credentials: Credentials) throws { throw Failure() }
    func delete() throws { throw Failure() }
}
