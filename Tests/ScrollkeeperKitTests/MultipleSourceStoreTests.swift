import Foundation
@testable import ScrollkeeperKit
import Testing
import TablesideAccounts

@MainActor
@Suite struct MultipleSourceStoreTests {
    private let harness = StoreHarness()
    private let store2 = FakeProvider(library: [FakeProvider.entitlement("Third Party Book", sku: "DT1")])

    init() {
        harness.otherProviders[.driveThruRPG] = store2
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
        harness.paizo.http.on(FakeProvider.downloadHost, text: "%PDF-fake")
    }

    @Test func unavailableSourceSaysWhatFailedAndWhere() {
        let error = SourceUnavailableError(operation: "Signing in", store: "DriveThruRPG")
        #expect(FailureMessage.text(for: error)
            == "Signing in failed: this version of Scrollkeeper can't reach DriveThruRPG.")
    }

    private var signedInToTheSecondStore: ScrollkeeperKit.AccountState {
        .signedIn(email: Credentials.applicationKeyAccount)
    }

    @Test func bothLibrariesSyncSideBySideAtLaunch() async {
        let store = await harness.makeSyncedStore()

        #expect(store.items.map(\.id).sorted() == ["DT1", "PZO1E", "PZO2E"])
        #expect(store.account == .signedIn(email: FakePaizo.account.email))
        #expect(store.account(for: .driveThruRPG) == signedInToTheSecondStore)
        let finished = SyncProgress(source: .driveThruRPG, isRunning: false, fetched: 1, total: 1, pagesChecked: 1)
        #expect(store.syncs[.driveThruRPG] == finished)
        #expect(harness.environment.settings.hasCompletedFullSync(for: .driveThruRPG))
    }

    @Test func fullSyncDropsOnlyWhatItsOwnStoreNoLongerLists() async {
        let store = await harness.makeSyncedStore()
        store2.library = []
        harness.paizo.installLibrary(records: Array(StoreHarness.records.prefix(2)))

        store.startFullSync()
        await store.waitUntilIdle()

        #expect(store.items.map(\.id) == ["PZO1E"])
    }

    @Test func secondStoresFullSyncKeepsPaizosTitles() async {
        let store = await harness.makeSyncedStore()
        store2.library = []

        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()

        #expect(store.items.map(\.id).sorted() == ["PZO1E", "PZO2E"])
    }

    @Test func refreshAsksEveryStoreForWhatIsNew() async {
        let store = await harness.makeSyncedStore()
        store2.library.append(FakeProvider.entitlement("Another Book", sku: "DT2"))

        store.startRefresh()
        await store.waitUntilIdle()

        #expect(store.item(id: "DT2") != nil)
        #expect(store.syncs[.driveThruRPG]?.newDownloads == 1)
        #expect(store.sync.isRefresh && store.sync.newDownloads == 0)
    }

    @Test func signingOutOfOneStoreKeepsTheOther() async {
        let store = await harness.makeSyncedStore()

        await store.signOut(from: .driveThruRPG)

        #expect(store.account(for: .driveThruRPG) == .signedOut)
        #expect(store.account == .signedIn(email: FakePaizo.account.email))
        #expect(store.items.map(\.id).sorted() == ["PZO1E", "PZO2E"])
        #expect(store.item(id: "PZO1E")?.metadata.isEmpty == false)
        #expect(harness.otherCredentials[.driveThruRPG]?.load() == nil)
        #expect(!harness.environment.settings.hasCompletedFullSync(for: .driveThruRPG))
        #expect(harness.environment.settings.hasCompletedFullSync(for: .paizo))
        await store.waitUntilIdle()
        #expect(await harness.makeSyncedStore().items.map(\.id).sorted() == ["PZO1E", "PZO2E"])
    }

    @Test func signingOutOfPaizoKeepsTheOtherStoresLibrary() async {
        let store = await harness.makeSyncedStore()

        await store.signOut()

        #expect(store.account == .signedOut)
        #expect(store.items.map(\.id) == ["DT1"])
        #expect(harness.credentials.load() == nil)
        #expect(!harness.environment.settings.hasCompletedFullSync)
    }

    @Test func signingInToTheSecondStoreStoresTheKeyAndSyncs() async {
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore()
        let store = await harness.makeSyncedStore()
        #expect(store.item(id: "DT1") == nil)

        await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        await store.waitUntilIdle()

        #expect(store.account(for: .driveThruRPG) == signedInToTheSecondStore)
        #expect(harness.otherCredentials[.driveThruRPG]?.load() == .applicationKey(FakeProvider.acceptedKey))
        #expect(store.item(id: "DT1") != nil)
    }

    @Test func rejectedKeyIsNotStored() async {
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore()
        let store = await harness.makeSyncedStore()

        await store.signIn(to: .driveThruRPG, with: .applicationKey("WRONG"))

        let rejected = FailureMessage.text(for: PaizoError.signInRejected)
        #expect(store.account(for: .driveThruRPG) == .failed(message: rejected))
        #expect(harness.otherCredentials[.driveThruRPG]?.load() == nil)
    }

    @Test func storeThisVersionCantReachRefusesSignInAndDownloads() async throws {
        _ = await harness.makeSyncedStore()
        let environment = harness.environment
        let paizoOnly = LibraryStore.providers(for: environment).filter { $0.key == .paizo }
        let store = LibraryStore(environment: environment, providers: paizoOnly)
        await store.start()
        await store.waitUntilIdle()

        await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        let item = try #require(store.item(id: "DT1"))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.download(target)
        await store.waitForDownloads()

        #expect(store.account(for: .driveThruRPG)
            == .failed(message: "Signing in failed: this version of Scrollkeeper can't reach DriveThruRPG."))
        #expect(store.downloads[target.id]
            == .failed("Downloading Third Party Book failed: this version of Scrollkeeper can't reach DriveThruRPG."))
    }

    @Test func eachStoreRunsNoMoreDownloadsThanItAllows() async {
        store2.library = (1...3).map { FakeProvider.entitlement("Book \($0)", sku: "DT\($0)") }
        let store = await harness.makeSyncedStore()
        let targets = store.items.filter { $0.id.hasPrefix("DT") }
            .map { store.locator.target(for: $0.editions[0], in: $0) }
        #expect(targets.count == 3)

        targets.forEach(store.download)

        let states = store.downloadJobs.map(\.state)
        #expect(states.filter { $0 == .inProgress(0) }.count == store2.maximumConcurrentDownloads)
        #expect(states.filter { $0 == .waiting }.count == 1)
        await store.waitForDownloads()
        #expect(targets.allSatisfy(store.isDownloaded))
    }

    @Test func storesThatCantAnswerLookupsAreNeverAskedAboutUpdates() async throws {
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "DT1"))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.download(target)
        await store.waitForDownloads()

        store.checkForFileUpdates(of: item)
        store.checkForFileUpdates()
        await store.waitUntilIdle()

        #expect(store.isDownloaded(target))
        #expect(store2.fileStatusLookups.isEmpty)
    }
}
