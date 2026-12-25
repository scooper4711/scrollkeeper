import Foundation
@testable import ScrollkeeperKit
import Testing
import TablesideAccounts

@MainActor
@Suite struct DemoModeTests {
    private func makeStore() async -> LibraryStore {
        let store = LibraryStore(environment: .demo(downloadDuration: 0.04, outside: StubHTTPClient()))
        await store.start()
        await store.waitUntilIdle()
        return store
    }

    @Test func demoRefusesOnePasswordSoARefusalCanBeShown() async throws {
        let store = await makeStore()
        let refused = Credentials(email: "demo@example.com", password: DemoHTTPClient.refusedPassword)

        await #expect(throws: SignInFailure(PaizoError.signInRejected)) {
            try await store.signIn(to: .paizo, with: refused)
        }
        try await store.signIn(to: .paizo, with: Credentials(email: "demo@example.com", password: "demo"))

        #expect(store.account == .signedIn(email: "demo@example.com"))
    }

    @Test func demoLibraryLoadsSignedInWithVariedTitles() async throws {
        let store = await makeStore()

        #expect(store.account == .signedIn(email: "demo@example.com"))
        // The demo's DriveThruRPG part adds one title of its own and a copy of the Player Rulebook.
        #expect(store.items.count == DemoCatalog.titles.count + BuiltInTitles.all.count + 1)
        #expect(store.account(for: .driveThruRPG) == .signedIn(email: nil))
        #expect(store.sync.failure.isEmpty)
        let lines = Set(store.items.map(\.classification.productLine))
        let expected: Set<ProductLine> = [
            .rulebook, .adventurePath, .adventure, .societyScenario, .bounty, .maps, .fiction
        ]
        #expect(lines.isSuperset(of: expected))
        let systems = Set(store.items.map(\.classification.gameSystem))
        #expect(systems.isSuperset(of: [.pathfinder2, .starfinder2]))

        let volume = try #require(store.item(id: "DEMO3002E"))
        #expect(volume.classification.series == "Demo Road")
        #expect(volume.classification.levelRange == 5...7)
        #expect(volume.author == "Blake Example")
        #expect(volume.pageCount == 96)
        let rulebook = try #require(store.item(id: "DEMO1001E"))
        #expect(rulebook.editions.count == 3 && rulebook.sources == [.paizo, .driveThruRPG])
        let thirdParty = try #require(store.item(id: "dtrpg-900001"))
        #expect(thirdParty.classification.gameSystem == .pathfinder2)
        #expect(thirdParty.classification.productLine == .adventure)
        #expect(thirdParty.author == "Gray Example")
    }

    @Test func demoDownloadTakesItsTimeAndProducesAFile() async throws {
        let store = await makeStore()
        let item = try #require(store.item(id: "DEMO1003E"))
        let target = try #require(store.quickActions(for: item).download)

        store.download(target)
        #expect(store.pendingDownloadCount == 1)
        await store.waitForDownloads()

        #expect(store.isDownloaded(target))
        let bundled = try #require(DemoFiles.bundled("rulebook.pdf"))
        #expect(try Data(contentsOf: target.localURL) == Data(contentsOf: bundled))
    }

    @Test func demoDriveThruCopyIsPreparedAndDownloaded() async throws {
        let store = await makeStore()
        let item = try #require(store.item(id: "DEMO1001E"))
        let edition = try #require(item.editions.first { $0.entitlement.source == .driveThruRPG })
        let target = store.locator.target(for: edition, in: item)

        store.download(target)
        await store.waitForDownloads()

        #expect(store.isDownloaded(target))
        #expect(target.localURL.lastPathComponent == "Sample Player Rulebook (DriveThruRPG).pdf")
    }

    @Test(arguments: ["products/1", "order_products/1/prepare", "nothing", "/elsewhere"])
    func demoDriveThruRefusesWhatItDoesNotKnow(path: String) throws {
        let base = path.hasPrefix("/") ? "https://api.drivethrurpg.com" : "https://api.drivethrurpg.com/api/vBeta/"
        let request = URLRequest(url: try #require(URL(string: base + path)))

        #expect(DemoDriveThru.response(to: request).statusCode == 404)
    }

    @Test func demoDownloadCanBeCanceled() async throws {
        let store = LibraryStore(environment: .demo(downloadDuration: 30, outside: StubHTTPClient()))
        await store.start()
        await store.waitUntilIdle()
        let item = try #require(store.item(id: "DEMO1003E"))
        let target = try #require(store.quickActions(for: item).download)

        store.download(target)
        store.cancelDownload(target)
        await store.waitForDownloads()

        #expect(!store.isDownloaded(target))
        #expect(store.downloadJobs.isEmpty)
    }

    @Test func demoModeIsChosenByALaunchArgument() {
        let demo = LibraryEnvironment.forLaunch(arguments: ["Scrollkeeper", LibraryEnvironment.demoArgument])
        #expect(demo.password(of: .paizo).email == "demo@example.com")
        #expect(demo.dataDirectory.lastPathComponent.hasPrefix("ScrollkeeperDemo-"))

        let live = LibraryEnvironment.forLaunch(arguments: ["Scrollkeeper"])
        #expect(live.dataDirectory.lastPathComponent == "Scrollkeeper")
    }

    @Test func demoDownloadsTakeAsLongAsTheLaunchArgumentSays() {
        let name = LibraryEnvironment.demoDownloadSecondsArgument

        #expect(LibraryEnvironment.demoDownloadDuration(in: ["Scrollkeeper", name, "120"]) == 120)
        #expect(LibraryEnvironment.demoDownloadDuration(in: ["Scrollkeeper"]) == 8)
        #expect(LibraryEnvironment.demoDownloadDuration(in: ["Scrollkeeper", name]) == 8)
        #expect(LibraryEnvironment.demoDownloadDuration(in: ["Scrollkeeper", name, "soon"]) == 8)
        #expect(LibraryEnvironment.demoDownloadDuration(in: ["Scrollkeeper", name, "0"]) == 8)
    }

    @Test func demoServerAnswersUnknownAddressesWithNotFound() async throws {
        let client = DemoHTTPClient()
        let unknown = try #require(URL(string: "https://store.paizo.com/nowhere"))
        #expect(try await client.send(URLRequest(url: unknown)).statusCode == 404)
        #expect(DemoCatalog.product(sku: "NOT-IN-DEMO") == nil)
    }

    @Test func inMemoryCredentialsCanBeSavedAndDeleted() throws {
        let store = InMemoryCredentialStore()
        #expect(store.load() == nil)
        try store.save(Credentials(email: "a@example.com", password: "x"))
        #expect(store.load()?.email == "a@example.com")
        try store.delete()
        #expect(store.load() == nil)
    }
}
