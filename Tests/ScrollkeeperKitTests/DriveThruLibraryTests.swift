import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import Testing

/// One Paizo book as each store names it (#61's table; DriveThruRPG's names as its API gives them).
struct ParityCase: Sendable, CustomTestStringConvertible {
    let sku: String
    let productID: String
    let paizoName: String
    let driveThruName: String
    let brand: String

    var testDescription: String { sku }

    static let all = [
        ParityCase(sku: "PZO12001E", productID: "579788", paizoName: "Pathfinder Player Core PDF",
                   driveThruName: "Pathfinder Player Core", brand: "Pathfinder 2E"),
        ParityCase(sku: "PZO160602E", productID: "576191",
                   paizoName: "Pathfinder Society Scenario #6-02: Rain Falls on the Mountain of Sea and Sky PDF",
                   driveThruName: "Pathfinder Society Scenario #6-02: Rain Falls on the Mountain of Sea and Sky",
                   brand: "Pathfinder Society 2E"),
        ParityCase(sku: "PZOPFB0001E", productID: "576856", paizoName: "Pathfinder Bounty #1: The Whitefang Wyrm PDF",
                   driveThruName: "Pathfinder Bounty #1: The Whitefang Wyrm", brand: "Pathfinder 2E"),
        ParityCase(sku: "PZO13007E", productID: "534295", paizoName: "Pathfinder Lost Omens: Draconic Codex PDF",
                   driveThruName: "Pathfinder Lost Omens: Draconic Codex", brand: "Pathfinder 2E"),
        ParityCase(sku: "PZO1110E", productID: "438184", paizoName: "Pathfinder Roleplaying Game: Core Rulebook PDF",
                   driveThruName: "Pathfinder Roleplaying Game Core Rulebook (1E, OGL)", brand: "Pathfinder 1E"),
        ParityCase(sku: "PZO22001E", productID: "525418", paizoName: "Starfinder Player Core PDF",
                   driveThruName: "Starfinder Player Core", brand: "Starfinder 2E")
    ]
}

@MainActor
@Suite(.timeLimit(.minutes(1))) struct DriveThruLibraryTests {
    private let thirdParty = FakeDriveThru.item(
        orderProductID: "9100", productID: "370048", name: "The Sunken Vault | PDF", publisherID: 77,
        filters: [("Rule System", "Pathfinder Second Edition Core"),
                  ("Product Type", "Campaigns, Adventures & Modules")]
    )

    /// A store signed in to the stores that sell `parity`'s book: Paizo when `paizo`, DriveThruRPG when `driveThru`.
    private func harness(for parity: ParityCase, paizo: Bool, driveThru: Bool) -> StoreHarness {
        let paizoRecords = paizo ? [Fixtures.record(id: "pz-1", name: parity.paizoName, sku: parity.sku)] : []
        let harness = StoreHarness(account: paizo ? FakePaizo.account : nil, records: paizoRecords)
        let fake = FakeDriveThru(http: harness.paizo.http)
        fake.installStorefront(products: [
            parity.sku: FakePaizo.productNode(sku: parity.sku, name: parity.paizoName, brand: parity.brand)
        ])
        if driveThru {
            harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))
            fake.installSignIn()
            fake.installLibrary([FakeDriveThru.item(orderProductID: "9001", productID: parity.productID,
                                                    name: parity.driveThruName)])
            fake.installProducts([parity.productID: FakeDriveThru.product(sku: parity.sku, name: parity.driveThruName)])
        }
        return harness
    }

    private func signedInHarness(items: [[String: Any]], products: [String: [String: Any]] = [:]) -> StoreHarness {
        let harness = StoreHarness()
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))
        let fake = FakeDriveThru(http: harness.paizo.http)
        fake.installSignIn()
        fake.installLibrary(items)
        fake.installProducts(products)
        return harness
    }

    @Test(arguments: ParityCase.all)
    func paizoBookIsClassifiedTheSameFromEitherStore(parity: ParityCase) async throws {
        let fromPaizo = try #require(await harness(for: parity, paizo: true, driveThru: false)
            .makeSyncedStore().item(id: parity.sku))
        let fromDriveThru = try #require(await harness(for: parity, paizo: false, driveThru: true)
            .makeSyncedStore().item(id: parity.sku))
        let fromBoth = try #require(await harness(for: parity, paizo: true, driveThru: true)
            .makeSyncedStore().item(id: parity.sku))

        #expect(fromDriveThru.classification == fromPaizo.classification)
        #expect(fromDriveThru.metadata == fromPaizo.metadata)
        #expect(fromBoth.classification == fromPaizo.classification)
        #expect(fromBoth.title == fromPaizo.title)
        #expect(Set(fromBoth.editions.map(\.entitlement.source)) == [.paizo, .driveThruRPG])
    }

    @Test func thirdPartyTitleIsClassifiedFromItsFiltersWithoutAskingPaizo() async throws {
        let harness = signedInHarness(items: [thirdParty], products: [
            "370048": FakeDriveThru.product(sku: "", name: "The Sunken Vault", categories: ["Other Publisher"],
                                            authors: ["A. Writer"])
        ])

        let store = await harness.makeSyncedStore()

        let item = try #require(store.item(id: "dtrpg-370048"))
        #expect(item.title == "The Sunken Vault")
        #expect(item.classification.gameSystem == .pathfinder2)
        #expect(item.classification.productLine == .adventure)
        #expect(item.metadata.author == "A. Writer")
        #expect(item.metadata.coverURL == "https://api.drivethrurpg.com/images/5549/cover.webp")
        let bodies = harness.paizo.http.requests.compactMap(\.httpBody)
            .compactMap { String(bytes: $0, encoding: .utf8) }
        #expect(!bodies.contains { $0.contains("dtrpg-") })
    }

    @Test func productsAreLookedUpOnceAndKeptBetweenLaunches() async throws {
        let product = FakeDriveThru.product(sku: "", name: "V")
        let harness = signedInHarness(items: [thirdParty], products: ["370048": product])
        let store = await harness.makeSyncedStore()
        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()
        _ = await harness.makeSyncedStore()

        #expect(harness.paizo.http.count(of: "vBeta/products/370048") == 1)
        let kept = harness.directory.url.appending(path: "data/\(DriveThruProductCatalog.fileName)")
        #expect(FileManager.default.fileExists(atPath: kept.path))
    }

    @Test func titleWhoseLookupFailedGetsItsDetailsAfterTheNextSync() async throws {
        let harness = signedInHarness(items: [thirdParty])
        harness.paizo.http.on("GET \(FakeDriveThru.api)products/", text: "", status: 500)
        let store = await harness.makeSyncedStore()
        #expect(store.item(id: "dtrpg-370048")?.metadata.summary == "")
        FakeDriveThru(http: harness.paizo.http).installProducts([
            "370048": FakeDriveThru.product(sku: "", name: "The Sunken Vault", authors: ["A. Writer"])
        ])

        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()

        let item = try #require(store.item(id: "dtrpg-370048"))
        #expect(item.metadata.author == "A. Writer")
        #expect(item.metadata.summary == "An adventure for 1st- through 4th-level characters.")
    }

    @Test func everyPageIsReadUntilAShortOne() async throws {
        let items = (1...51).map {
            FakeDriveThru.item(orderProductID: String(9_000 + $0), productID: String(100 + $0), name: "Book \($0)",
                               publisherID: 77)
        }
        let harness = signedInHarness(items: items)

        let store = await harness.makeSyncedStore()

        #expect(store.items.filter { $0.id.hasPrefix("dtrpg-") }.count == 51)
        #expect(harness.paizo.http.count(of: "order_products?") == 2)
        #expect(store.syncs[.driveThruRPG]?.failure == "")
    }

    @Test func unreadableItemKeepsWhatTheSyncDidNotSee() async throws {
        let harness = signedInHarness(items: [thirdParty])
        let store = await harness.makeSyncedStore()
        harness.paizo.http.on("GET \(FakeDriveThru.api)order_products?", text: "[\"not an item\"]")

        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()

        #expect(store.item(id: "dtrpg-370048") != nil)
        #expect(store.syncs[.driveThruRPG]?.failure.contains("DriveThruRPG") == true)
    }

    @Test func fileIsPreparedAndDownloaded() async throws {
        let harness = signedInHarness(items: [thirdParty])
        FakeDriveThru(http: harness.paizo.http).installDownload(orderProductID: "9100", preparingChecks: 0)
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "dtrpg-370048"))
        let target = store.locator.target(for: item.editions[0], in: item)

        store.download(target)
        await store.waitForDownloads()

        #expect(store.isDownloaded(target))
        #expect(try String(contentsOf: target.localURL, encoding: .utf8) == "%PDF-dtrpg")
    }

    @Test func signingOutKeepsTheTitlesAndTheirProductDetails() async throws {
        let product = FakeDriveThru.product(sku: "", name: "V")
        let harness = signedInHarness(items: [thirdParty], products: ["370048": product])
        let store = await harness.makeSyncedStore()
        let kept = harness.directory.url.appending(path: "data/\(DriveThruProductCatalog.fileName)")
        #expect(FileManager.default.fileExists(atPath: kept.path))

        try await store.signOut(from: .driveThruRPG)

        #expect(FileManager.default.fileExists(atPath: kept.path))
        #expect(store.item(id: "dtrpg-370048") != nil)
        #expect(store.item(id: "PZO1E") != nil)
    }

    /// People make a new key for the account they have. Only the kept details know the SKU of a book sold no longer.
    @Test func aNewKeyKeepsABookTakenOffSaleSorted() async throws {
        let product = FakeDriveThru.product(sku: "PZO9999E", name: "The Sunken Vault")
        let harness = signedInHarness(items: [thirdParty], products: ["370048": product])
        let store = await harness.makeSyncedStore()
        #expect(store.item(id: "PZO9999E") != nil)
        FakeDriveThru(http: harness.paizo.http).installProducts([:])
        try harness.otherCredentials[.driveThruRPG]?.save(.applicationKey("OLD-KEY"))

        try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeDriveThru.key))
        await store.waitUntilIdle()

        #expect(store.item(id: "PZO9999E") != nil, "the details learned while it was on sale are gone")
        #expect(store.item(id: "dtrpg-370048") == nil)
    }

    @Test func anotherAccountsListingDropsTheDetailsItDoesNotHave() async throws {
        let mine = FakeDriveThru.product(sku: "PZO9999E", name: "The Sunken Vault")
        let harness = signedInHarness(items: [thirdParty], products: ["370048": mine])
        let store = await harness.makeSyncedStore()
        let fake = FakeDriveThru(http: harness.paizo.http)
        fake.installLibrary([FakeDriveThru.item(orderProductID: "9200", productID: "370099", name: "Another Vault")])
        fake.installProducts(["370099": FakeDriveThru.product(sku: "PZO8888E", name: "Another Vault")])
        try harness.otherCredentials[.driveThruRPG]?.save(.applicationKey("OLD-KEY"))

        try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeDriveThru.key))
        await store.waitUntilIdle()

        let file = harness.environment.dataDirectory.appending(path: DriveThruProductCatalog.fileName)
        let kept = try JSONDecoder().decode(StoredProducts.self, from: Data(contentsOf: file))
        #expect(Set(kept.products.keys) == ["370099"])
        try await store.removeLibrary(AlsoRemoved())
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test @MainActor func keyIsCheckedWithDriveThruRPGThenKept() async throws {
        let product = FakeDriveThru.product(sku: "", name: "V")
        let harness = signedInHarness(items: [thirdParty], products: ["370048": product])
        let kept = MemoryCredentialStore()
        harness.otherCredentials[.driveThruRPG] = kept
        let store = await harness.makeSyncedStore()

        await #expect(throws: SignInFailure(DriveThruError.signInRejected)) {
            try await store.signIn(to: .driveThruRPG, with: .applicationKey("WRONG"))
        }
        #expect(kept.load() == nil)
        try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeDriveThru.key))
        await store.waitUntilIdle()

        #expect(store.account(for: .driveThruRPG) == .signedIn(email: nil))
        #expect(kept.load() == .applicationKey(FakeDriveThru.key))
        #expect(store.item(id: "dtrpg-370048") != nil)
    }
}
