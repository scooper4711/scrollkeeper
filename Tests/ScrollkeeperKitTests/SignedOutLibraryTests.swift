import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// The library after Sign Out (#185): it shows, its downloads open, and nothing is asked of the store.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct SignedOutLibraryTests {
    private let harness = StoreHarness()

    @Test func aLaunchWhileSignedOutAsksNothing() async throws {
        let store = await harness.makeSyncedStore()
        try await store.signOut(from: .paizo)
        let requests = harness.paizo.http.requests.count

        let relaunched = await harness.makeSyncedStore()
        relaunched.startRefresh()
        relaunched.startFullSync()
        let item = try #require(relaunched.item(id: "PZO1E"))
        relaunched.checkForFileUpdates(of: item)
        await relaunched.waitUntilIdle()

        #expect(harness.paizo.http.requests.count == requests)
        #expect(relaunched.items.count == 2)
        #expect(relaunched.signedOutSources == [.paizo])
    }

    @Test func aTitleNotOnTheDeviceNeedsASignIn() async throws {
        let store = await harness.makeSyncedStore()
        try await store.signOut(from: .paizo)
        let item = try #require(store.item(id: "PZO1E"))
        let target = store.locator.target(for: item.editions[0], in: item)
        let requests = harness.paizo.http.requests.count

        let actions = store.quickActions(for: item)
        #expect(actions.isEmpty && actions.signIn == .paizo)
        store.download(target)
        await store.waitForDownloads()

        let refusal = SignedOutError(name: target.remote.displayName, store: "Paizo")
        #expect(store.downloads[target.id] == .failed(refusal.localizedDescription))
        #expect(harness.paizo.http.requests.count == requests)
        await #expect(throws: HandoffError.signedOutOfStore(title: item.title, store: .paizo)) {
            _ = try await store.handoffFiles(for: HandoffRequest(sku: "PZO1E", app: .pluck))
        }
    }

    @Test func aDownloadedTitleStillOpens() async throws {
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "PZO2E"))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.download(target)
        await store.waitForDownloads()

        try await store.signOut(from: .paizo)

        #expect(store.quickActions(for: item).open == target)
        #expect(try await store.handoffFiles(for: HandoffRequest(sku: "PZO2E", app: .pluck)) == [target.localURL])
    }

    @Test func theSameAccountListsInFullBehindTheKeptTitles() async throws {
        let store = await harness.makeSyncedStore()
        try await store.signOut(from: .paizo)
        let pages = harness.paizo.http.count(of: "customer-library")

        try await store.signIn(to: .paizo, with: FakePaizo.account)
        #expect(store.items.count == 2)
        await store.waitUntilIdle()

        #expect(harness.paizo.http.count(of: "customer-library") > pages)
        #expect(store.signedOutSources.isEmpty)
    }

    @Test func aReplacedListLeavesTheDescriptionsOfASignedOutStore() async throws {
        let paizo = TwoCustomerPaizo(http: harness.paizo.http)
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
        harness.otherProviders[.driveThruRPG] = FakeProvider(library: [FakeProvider.entitlement("Book", sku: "DT2")])
        let store = await harness.makeSyncedStore()
        store.snapshot.metadata["DT2"] = ProductMetadata(sku: "DT2")
        try await store.signOut(from: .driveThruRPG)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.items.map(\.id).sorted() == ["DT2", "PZO2E"])
        #expect(store.snapshot.metadata["DT2"] != nil)
        #expect(paizo.http.count(of: "customer-library") > 1)
    }

    @Test func aKeyTheKeychainRefusesCostsOneListingButNoTitles() async throws {
        harness.otherProviders[.driveThruRPG] = FakeProvider(library: [FakeProvider.entitlement("Book", sku: "DT1")])
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey("OLD-KEY"))
        _ = await harness.makeSyncedStore()
        var environment = harness.environment
        environment.passwords[.driveThruRPG] = .forgetful(ReadOnlyCredentialStore(kept: .applicationKey("OLD-KEY")))
        let providers = LibraryStore.providers(for: environment).merging(harness.otherProviders) { _, other in other }
        let store = LibraryStore(environment: environment, providers: providers)
        await store.start()

        await #expect(throws: SignInFailure.self) {
            try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        }

        #expect(!environment.settings.hasCompletedFullSync(for: .driveThruRPG))
        #expect(store.item(id: "DT1") != nil && store.account(for: .driveThruRPG) == .signedIn(email: nil))
    }

    /// Whose key it is only the listing says, so also the kept one, entered again, lists the library.
    @Test func everyKeyThatIsEnteredListsDriveThruRPGAgain() async throws {
        let provider = FakeProvider(library: [FakeProvider.entitlement("Old Book", sku: "DT1")])
        harness.otherProviders[.driveThruRPG] = provider
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey("OLD-KEY"))
        let store = await harness.makeSyncedStore()
        provider.library = [FakeProvider.entitlement("New Book", sku: "DT2")]

        try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        await store.waitUntilIdle()
        #expect(store.item(id: "DT2") != nil && store.item(id: "DT1") == nil)

        provider.library.append(FakeProvider.entitlement("Newer Book", sku: "DT3"))
        try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        await store.waitUntilIdle()
        #expect(store.item(id: "DT2") != nil && store.item(id: "DT3") != nil)
    }
}
