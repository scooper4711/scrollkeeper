import Foundation
@testable import ScrollkeeperKit
import Testing

/// Products taken off sale, failed lookups and a busy DriveThruRPG.
@Suite struct DriveThruProductCatalogTests {
    private let http = StubHTTPClient()
    private let clock = SleepRecorder()
    private let directory = TemporaryDirectory()
    private let withdrawn = FakeDriveThru.item(
        orderProductID: "9200", productID: "411111", name: "The Old Keep | PDF", publisherID: 77,
        filters: [("Rule System", "Pathfinder Second Edition Core"), ("Product Type", "Setting Guides")],
        shortDescription: "A ruined keep for 3rd-level heroes."
    )

    private func makeCatalog() -> DriveThruProductCatalog {
        let session = DriveThruSession(http: http, credentials: MemoryCredentialStore(), timing: clock.timing)
        let client = DriveThruCatalogClient(http: http, session: session, timing: clock.timing)
        return DriveThruProductCatalog(
            client: client, resolver: DriveThruSKUResolver(storefront: StorefrontClient(http: http)),
            endpoints: .standard, directory: directory.url
        )
    }

    private func items(_ records: [[String: Any]]) throws -> [DriveThruOrderProduct] {
        try records.map { try DriveThruJSON.decode(DriveThruOrderProduct.self, from: Fixtures.jsonData($0)) }
    }

    private var keptFile: URL { directory.url.appending(path: DriveThruProductCatalog.fileName) }

    private let onSale = FakeDriveThru.item(orderProductID: "9201", productID: "422222", name: "New Book",
                                            publisherID: 77)

    @Test func productOffSaleFromTheStartIsDescribedFromTheListingAndKept() async throws {
        FakeDriveThru(http: http).installProducts(["422222": FakeDriveThru.product(sku: "", name: "New Book")])

        // Oldest first: the product off sale is met before any lookup has given details.
        let found = await makeCatalog().info(for: try items([withdrawn, onSale]))
        let info = try #require(found["411111"])

        #expect(info.titleKey == "dtrpg-411111")
        #expect(info.metadata.summary == "A ruined keep for 3rd-level heroes.")
        #expect(info.metadata.brand == "Pathfinder 2E Core")
        #expect(info.metadata.categoryPath == ["Setting Guides"])
        #expect(info.metadata.coverURL == "https://api.drivethrurpg.com/images/77/411111.webp")
        _ = await makeCatalog().info(for: try items([withdrawn]))
        #expect(http.count(of: "products/411111") == 1)
    }

    @Test func refusalsBeforeAnyLookupSucceededAreNotKept() async throws {
        FakeDriveThru(http: http).installProducts([:])

        let info = try #require(await makeCatalog().info(for: try items([withdrawn]))["411111"])
        _ = await makeCatalog().info(for: try items([withdrawn]))

        #expect(info.metadata.summary == "A ruined keep for 3rd-level heroes.")
        #expect(http.count(of: "products/411111") == 2)
        #expect(!FileManager.default.fileExists(atPath: keptFile.path))
    }

    @Test func refusalOnAnEarlierPageIsKeptOnceALaterPageGivesDetails() async throws {
        FakeDriveThru(http: http).installProducts(["422222": FakeDriveThru.product(sku: "", name: "New Book")])
        let catalog = makeCatalog()

        _ = await catalog.info(for: try items([withdrawn]))
        #expect(!FileManager.default.fileExists(atPath: keptFile.path))
        _ = await catalog.info(for: try items([onSale]))
        let kept = await makeCatalog().info(for: try items([withdrawn]))

        #expect(kept["411111"]?.metadata.summary == "A ruined keep for 3rd-level heroes.")
        #expect(http.count(of: "products/411111") == 1)
    }

    @Test func detailsLearnedBeforeAProductWasPulledAreKept() async throws {
        var earlier = DriveThruProductInfo(productID: "411111", paizoSKU: "", metadata: ProductMetadata(sku: ""))
        earlier.metadata.summary = "The full description from when it was on sale."
        let olderFile = StoredProducts(version: 0, products: ["411111": earlier])
        try JSONEncoder().encode(olderFile).write(to: keptFile)
        FakeDriveThru(http: http).installProducts([:])

        let info = try #require(await makeCatalog().info(for: try items([withdrawn]))["411111"])

        #expect(info.metadata.summary == "The full description from when it was on sale.")
        #expect(http.count(of: "products/411111") == 1)
        let rewritten = try JSONDecoder().decode(StoredProducts.self, from: Data(contentsOf: keptFile))
        #expect(rewritten.version == DriveThruProductCatalog.version)
        #expect(rewritten.products["411111"] == earlier)
    }

    @Test func olderFileIsLookedUpAgainWhenTheProductIsStillOnSale() async throws {
        let earlier = DriveThruProductInfo(productID: "411111", paizoSKU: "", metadata: ProductMetadata(sku: ""))
        try JSONEncoder().encode(StoredProducts(version: 0, products: ["411111": earlier])).write(to: keptFile)
        FakeDriveThru(http: http).installProducts(["411111": FakeDriveThru.product(sku: "", name: "The Old Keep")])

        let info = try #require(await makeCatalog().info(for: try items([withdrawn]))["411111"])

        #expect(info.metadata.summary == "An adventure for 1st- through 4th-level characters.")
    }

    @Test func failedLookupIsNotKeptAndIsTriedAgain() async throws {
        http.on("GET \(FakeDriveThru.api)products/", text: "", status: 500)
        let catalog = makeCatalog()

        let first = try #require(await catalog.info(for: try items([withdrawn]))["411111"])
        #expect(first.metadata.summary == "A ruined keep for 3rd-level heroes.")
        #expect(await catalog.metadata(forKeys: ["dtrpg-411111"]).isEmpty)
        FakeDriveThru(http: http).installProducts(["411111": FakeDriveThru.product(sku: "", name: "The Old Keep")])

        _ = await catalog.info(for: try items([withdrawn]))

        #expect(await catalog.metadata(forKeys: ["dtrpg-411111"]).map(\.summary)
            == ["An adventure for 1st- through 4th-level characters."])
    }

    @Test func busyStoreIsNotAskedAboutTheRestOfTheProducts() async throws {
        http.on("GET \(FakeDriveThru.api)products/", text: "", status: 503)
        let records = (1...3).map {
            FakeDriveThru.item(orderProductID: String(9_300 + $0), productID: String(420_000 + $0), name: "Book \($0)",
                               publisherID: 77)
        }

        let found = await makeCatalog().info(for: try items(records))

        #expect(found.count == 3)
        #expect(http.count(of: "vBeta/products/") == 3)
        #expect(clock.sleeps == [15, 30])
        #expect(!FileManager.default.fileExists(atPath: keptFile.path))
    }

    @Test func removingTheAccountForgetsTheTokenToo() async throws {
        let fake = FakeDriveThru(http: http)
        fake.installSignIn()
        let credentials = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))
        let provider = DriveThruProvider(http: http, password: .forgetful(credentials), directory: directory.url,
                                         timing: clock.timing)
        _ = try await provider.session.token()

        await provider.endSession()
        _ = try await provider.session.token()

        #expect(http.count(of: "auth_key") == 2)
    }
}
