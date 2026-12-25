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

    @Test func signingOutOfOneStoreDoesNotWaitForTheOthersSync() async throws {
        let store = await harness.makeSyncedStore()
        let gate = Gate()
        store2.listingGate = gate
        store.startFullSync(of: .driveThruRPG)

        try await store.signOut(from: .paizo)

        #expect(store.account == .signedOut)
        #expect(store.syncs[.driveThruRPG]?.isRunning == true)
        #expect(store.items.map(\.id).sorted() == ["DT1", "PZO1E", "PZO2E"])
        await gate.open()
        await store.waitUntilIdle()
        #expect(store.items.map(\.id).sorted() == ["DT1", "PZO1E", "PZO2E"])
    }

    /// A new sign-in to Paizo with the same account doesn't wait for the old sync.
    @Test func signingInAgainWhileTheOldSyncStopsKeepsTheNewLibrary() async throws {
        let paizo = FakeProvider(source: .paizo, library: [FakeProvider.entitlement("Old Book", sku: "PZO3E")])
        harness.otherProviders[.paizo] = paizo
        let store = await harness.makeSyncedStore()
        let gate = Gate()
        paizo.listingGate = gate
        store.startFullSync(of: .paizo)

        let signOut = Task { try await store.signOut(from: .paizo) }
        await Task.yield()
        paizo.library = [FakeProvider.entitlement("New Book", sku: "PZO4E")]
        let account = Credentials(email: FakePaizo.account.email, password: FakeProvider.acceptedKey)
        try await store.signIn(to: .paizo, with: account)
        await gate.open()
        try await signOut.value
        await store.waitUntilIdle()

        #expect(store.account == .signedIn(email: account.email))
        #expect(store.items.map(\.id).sorted() == ["DT1", "PZO4E"])
        #expect(harness.environment.settings.hasCompletedFullSync(for: .paizo))
    }

    /// An application key waits for it: it may be another account's, and must not find the old list marked complete.
    @Test func enteringAKeyWhileTheOldSyncStopsKeepsTheNewLibrary() async throws {
        let store = await harness.makeSyncedStore()
        let gate = Gate()
        store2.listingGate = gate
        store.startFullSync(of: .driveThruRPG)

        let signOut = Task { try await store.signOut(from: .driveThruRPG) }
        await Task.yield()
        store2.library = [FakeProvider.entitlement("New Book", sku: "DT2")]
        let signIn = Task {
            try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        }
        await Task.yield()
        await gate.open()
        try await signOut.value
        try await signIn.value
        await store.waitUntilIdle()

        #expect(store.account(for: .driveThruRPG) == .signedIn(email: nil))
        #expect(store.items.map(\.id).sorted() == ["DT2", "PZO1E", "PZO2E"])
        #expect(harness.environment.settings.hasCompletedFullSync(for: .driveThruRPG))
    }
}
