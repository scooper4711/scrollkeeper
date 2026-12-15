import Foundation
@testable import ScrollkeeperKit
import Testing
import TablesideAccounts

/// What a second store's sync and sign-out must never do to the other store's library.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct MultipleSourceSignOutTests {
    private let harness = StoreHarness()
    private let store2 = FakeProvider(library: [FakeProvider.entitlement("Third Party Book", sku: "DT1")])

    init() {
        harness.otherProviders[.driveThruRPG] = store2
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
    }

    @Test func pageFromOneStoreNeverReplacesAnotherStoresEntitlement() async throws {
        var lookalike = FakeProvider.entitlement("Lookalike", sku: "DT9")
        lookalike.packageID = "ap-single"
        lookalike.source = .paizo
        store2.library = [lookalike]

        let store = await harness.makeSyncedStore()

        let sameID = store.snapshot.entitlements.filter { $0.packageID == "ap-single" }
        #expect(Set(sameID.map(\.source)) == [.paizo, .driveThruRPG])
        let paizos = try #require(sameID.first { $0.source == .paizo })
        #expect(paizos.resolvedSKU == "PZO1E")
    }

    @Test func signingOutOfOneStoreDoesNotWaitForTheOthersSync() async {
        let store = await harness.makeSyncedStore()
        let gate = Gate()
        store2.listingGate = gate
        store.startFullSync(of: .driveThruRPG)

        await store.signOut(from: .paizo)

        #expect(store.account == .signedOut)
        #expect(store.syncs[.driveThruRPG]?.isRunning == true)
        #expect(store.items.map(\.id) == ["DT1"])
        await gate.open()
        await store.waitUntilIdle()
        #expect(store.items.map(\.id) == ["DT1"])
    }

    @Test func storedAccountWhoseSignInFailedKeepsItsLibrary() async {
        let store = await harness.makeSyncedStore()
        store.accounts[.paizo] = .failed(message: "Paizo did not answer.")

        await store.signOut(from: .driveThruRPG)

        #expect(store.items.map(\.id).sorted() == ["PZO1E", "PZO2E"])
        #expect(store.item(id: "PZO1E")?.metadata.isEmpty == false)
    }

    @Test func failedSignInWithoutStoredAccountDoesNotCountAsAnAccount() async {
        try? harness.credentials.delete()
        let store = await harness.makeSyncedStore()
        store.accounts[.paizo] = .failed(message: "Paizo did not accept the email and password.")

        await store.signOut(from: .driveThruRPG)

        #expect(store.items.isEmpty)
    }

    @Test func signingInAgainWhileTheOldSyncStopsKeepsTheNewLibrary() async {
        let store = await harness.makeSyncedStore()
        let gate = Gate()
        store2.listingGate = gate
        store.startFullSync(of: .driveThruRPG)

        let signOut = Task { await store.signOut(from: .driveThruRPG) }
        await Task.yield()
        store2.library = [FakeProvider.entitlement("New Book", sku: "DT2")]
        await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        await gate.open()
        await signOut.value
        await store.waitUntilIdle()

        #expect(store.account(for: .driveThruRPG) == .signedIn(email: Credentials.applicationKeyAccount))
        #expect(store.items.map(\.id).sorted() == ["DT2", "PZO1E", "PZO2E"])
        #expect(harness.environment.settings.hasCompletedFullSync(for: .driveThruRPG))
    }
}
