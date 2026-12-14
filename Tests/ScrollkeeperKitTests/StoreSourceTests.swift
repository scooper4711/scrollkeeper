import Foundation
@testable import ScrollkeeperKit
import Testing

/// What a library from two stores looks like: the store filter, editions from both stores, their file names.
@MainActor
@Suite struct StoreSourceTests {
    private let harness = StoreHarness()
    private let store2 = FakeProvider(library: [
        FakeProvider.entitlement("Third Party Book", sku: "DT1"),
        FakeProvider.entitlement("Pathfinder Adventure PDF - Single File", sku: "PZO1E")
    ])

    init() {
        harness.otherProviders[.driveThruRPG] = store2
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
    }

    @Test func titleBoughtFromBothStoresShowsUnderEach() async throws {
        let store = await harness.makeSyncedStore()
        let merged = try #require(store.item(id: "PZO1E"))
        #expect(merged.sources == [.paizo, .driveThruRPG] && merged.isFromSeveralStores)
        #expect(store.showsSourceFilter)
        #expect(store.facets.count(for: .source(.driveThruRPG)) == 2)
        #expect(store.facets.count(for: .source(.paizo)) == 2)

        store.query.source = .driveThruRPG
        #expect(store.visibleItems.map(\.id).sorted() == ["DT1", "PZO1E"])
        store.query.source = nil
        store.query.scope = .source(.paizo)
        #expect(store.visibleItems.map(\.id).sorted() == ["PZO1E", "PZO2E"])
        #expect(store.query.hasFilters == false)
    }

    @Test func storeFilterGoesWithTheSecondStore() async {
        let store = await harness.makeSyncedStore()
        store.query.source = .driveThruRPG
        store.query.scope = .source(.driveThruRPG)
        #expect(store.query.hasFilters)

        await store.signOut(from: .driveThruRPG)

        #expect(!store.showsSourceFilter)
        #expect(store.query.source == nil && store.query.scope == .all)
    }

    @Test func removingAStoreForgetsTheDescriptionsOnlyItsTitlesUsed() async {
        let store = await harness.makeSyncedStore()
        store.snapshot.metadata["DT1"] = ProductMetadata(sku: "DT1")
        #expect(store.snapshot.metadata["PZO1E"] != nil)

        await store.signOut(from: .driveThruRPG)

        #expect(store.snapshot.metadata["DT1"] == nil)
        #expect(store.snapshot.metadata["PZO1E"] != nil, "a title bought from Paizo too keeps its description")
        await store.waitUntilIdle()
        let saved = await LibraryRepository(directory: harness.directory.url.appending(path: "data")).load()
        #expect(saved.metadata["DT1"] == nil && saved.metadata["PZO1E"] != nil)
        #expect(!store.requestedSKUs.contains("DT1"))
    }

    @Test func storeAddedAgainInTheSameLaunchIsDescribedAgain() async {
        let store = await harness.makeSyncedStore()
        store.requestedSKUs.insert("DT1")
        store.snapshot.metadata["DT1"] = ProductMetadata(sku: "DT1")

        await store.signOut(from: .driveThruRPG)
        await store.signIn(applicationKey: FakeProvider.acceptedKey)
        await store.waitUntilIdle()

        #expect(store.requestedSKUs.contains("DT1"), "the title's description was not asked for again")
    }

    @Test func copyFromAnotherStoreNeverRenamesAPaizoFile() async throws {
        let store = await harness.makeSyncedStore()
        let merged = try #require(store.item(id: "PZO1E"))
        let names = merged.editions.map { store.locator.target(for: $0, in: merged).localURL.lastPathComponent }

        #expect(names.contains("Pathfinder Adventure PDF - Single File.pdf"))
        #expect(names.contains("Pathfinder Adventure PDF - Single File (DriveThruRPG).pdf"))
    }

    @Test func quickDownloadPrefersPaizoBetweenEqualEditions() async throws {
        let store = await harness.makeSyncedStore()
        let merged = try #require(store.item(id: "PZO1E"))

        let target = try #require(store.quickActions(for: merged).download)

        #expect(target.remote.source == .paizo)
    }

    @Test func emptyKeyIsNotSentToDriveThruRPG() async {
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore()
        let store = await harness.makeSyncedStore()
        #expect(!store.showsSourceFilter && store.hasAnyAccount)

        await store.signIn(applicationKey: "  \n")

        #expect(store.account(for: .driveThruRPG)
            == .failed(message: "Enter the application key from your DriveThruRPG account."))
        await store.signIn(applicationKey: " \(FakeProvider.acceptedKey) ")
        #expect(harness.otherCredentials[.driveThruRPG]?.load() == .applicationKey(FakeProvider.acceptedKey))
    }

    @Test func eachRunningSyncIsShownWithItsStore() async {
        let store = await harness.makeSyncedStore()
        let gate = Gate()
        store2.listingGate = gate
        store.startFullSync()

        #expect(store.isSyncing)
        #expect(store.visibleSyncs.map(\.source) == [.paizo, .driveThruRPG])
        #expect(store.visibleSyncs.last?.progress.source == .driveThruRPG)
        await gate.open()
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.isEmpty && !store.isSyncing)
    }
}
