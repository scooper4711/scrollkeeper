import Foundation
@testable import ScrollkeeperKit
import Testing

@Suite struct DriveThruMappingTests {
    private func decoded(_ record: [String: Any]) throws -> DriveThruOrderProduct {
        try DriveThruJSON.decode(DriveThruOrderProduct.self, from: Fixtures.jsonData(record))
    }

    private func info(_ productID: String, sku: String = "") -> DriveThruProductInfo {
        DriveThruProductInfo(productID: productID, paizoSKU: sku, metadata: ProductMetadata(sku: ""))
    }

    @Test func eachFileBecomesOneEditionOfTheProduct() throws {
        let item = try decoded(FakeDriveThru.item(
            orderProductID: "9001", productID: "370048", name: "Hex Crawl Kit | PDF", publisherID: 77,
            files: [.init(index: 0, name: "Hex Crawl Kit.pdf", checksum: "aa"),
                    .init(index: 1, name: "Hex Tiles.zip", title: "Hex Tiles", checksum: "bb")],
            filters: [("Product Type", "Battlemaps")]
        ))

        let entitlements = DriveThruMapping.entitlements(for: item, info: info("370048"))

        #expect(entitlements.map(\.packageID) == ["dtrpg-9001-0", "dtrpg-9001-1"])
        #expect(entitlements.map(\.displayName) == ["Hex Crawl Kit - Hex Crawl Kit", "Hex Crawl Kit - Hex Tiles"])
        #expect(entitlements.allSatisfy { $0.source == .driveThruRPG && $0.resolvedSKU == "dtrpg-370048" })
        #expect(entitlements.map(\.filePath) == ["order_products/9001/files/0", "order_products/9001/files/1"])
        #expect(entitlements.map(\.checksum) == ["aa", "bb"])
        #expect(entitlements[0].productName == "Hex Crawl Kit")
        #expect(entitlements[0].categoryPath == ["Battlemaps"])
        #expect(entitlements[0].dateUpdated == DriveThruJSON.date("2026-08-12T10:00:00-05:00"))
    }

    @Test func singleFileProductIsNamedAfterTheProduct() throws {
        let item = try decoded(FakeDriveThru.item(orderProductID: "9001", productID: "579788",
                                                  name: "Pathfinder Player Core"))

        let entitlements = DriveThruMapping.entitlements(for: item, info: info("579788", sku: "PZO12001E"))
        let entitlement = try #require(entitlements.first)

        #expect(entitlement.displayName == "Pathfinder Player Core")
        #expect(entitlement.resolvedSKU == "PZO12001E")
    }

    @Test(arguments: [
        (["token.png"], false), (["roll20.url", "module.json"], false), (["maps.zip"], true), (["novel.epub"], true)
    ])
    func onlyItemsWithADocumentOrAnArchiveAreListed(fileNames: [String], isListed: Bool) throws {
        let files = fileNames.enumerated().map { FakeDriveThru.File(index: $0.offset, name: $0.element) }
        let item = try decoded(FakeDriveThru.item(orderProductID: "1", productID: "2", name: "X", files: files))
        #expect(DriveThruMapping.isLibraryItem(item) == isListed)
    }

    @Test func bundleWithoutFilesIsNotListed() throws {
        var record = FakeDriveThru.item(orderProductID: "1", productID: "2", name: "Bundle")
        record["files"] = []
        #expect(!DriveThruMapping.isLibraryItem(try decoded(record)))
    }

    @Test func artPacksAreSavedElsewhere() throws {
        let item = try decoded(FakeDriveThru.item(
            orderProductID: "1", productID: "2", name: "Fantasy Stock Art", publisherID: 77,
            files: [.init(index: 0, name: "art.zip")], filters: [("Product Type", "Stock Art")]
        ))
        let entitlement = try #require(DriveThruMapping.entitlements(for: item, info: info("2")).first)
        let edition = Edition(entitlement: entitlement, kind: .other, label: "ZIP")
        #expect(edition.isSavedElsewhere && !edition.isUnpackedArchive)
    }

    @Test func productDetailsBecomeMetadata() throws {
        let item = try decoded(FakeDriveThru.item(
            orderProductID: "1", productID: "534295", name: "Pathfinder Lost Omens: Draconic Codex",
            filters: [("Product Type", "Setting Guides"), ("Rule System", "Pathfinder Official")]
        ))
        let product = try DriveThruJSON.decode(DriveThruProductRecord.self, from: Fixtures.jsonData(
            FakeDriveThru.product(sku: "PZO13007E", name: "Pathfinder Lost Omens: Draconic Codex",
                                  categories: ["Paizo", "Pathfinder 2E Remaster"], authors: ["A. Writer", "B. Writer"],
                                  pageCount: "234",
                                  description: "<p>Dragons &amp; more<br/>for <b>all</b>&nbsp;levels.</p>")
        ))

        let metadata = DriveThruMapping.metadata(item: item, product: product, endpoints: .standard)

        #expect(metadata.name == "Pathfinder Lost Omens: Draconic Codex")
        #expect(metadata.brand == "Pathfinder 2E Remaster")
        #expect(metadata.categoryPath == ["Setting Guides"])
        #expect(metadata.author == "A. Writer, B. Writer")
        #expect(metadata.pageCount == 234)
        #expect(metadata.summary == "Dragons & more\nfor all levels.")
        #expect(metadata.coverURL == "https://api.drivethrurpg.com/images/5549/cover.webp")
    }

    @Test(arguments: [
        ("Pathfinder Second Edition Core", "Pathfinder 2E Core"),
        ("Starfinder First Edition", "Starfinder 1E"),
        ("Savage Worlds", "Savage Worlds")
    ])
    func ruleSystemNamesTheBrandWithoutPaizoCategories(ruleSystem: String, brand: String) {
        let filters = [
            DriveThruFilter(group: "Rule System", name: ruleSystem), DriveThruFilter(group: "Genre", name: "Fantasy")
        ]
        #expect(DriveThruMapping.brand(categories: ["Paizo"], filters: filters) == brand)
    }

    @Test(arguments: [
        ("Ooze Art Pack (Pathfinder Infinite)", [("Product Type", "Stock Art")], "Pathfinder 2E"),
        ("Aberrations Art Pack (Pathfinder Inifinite)", [], "Pathfinder 2E"),
        ("Animal Art Pack (Pathfinder Infinite)", [("Rule System", "Pathfinder / Starfinder")], "Pathfinder 2E"),
        ("Pathfinder Society Infinite Asset Pack", [], "Pathfinder 2E"),
        ("Gods Art Pack (Starfinder Infinite)", [], ""),
        ("Old Book (Pathfinder Infinite)", [("Rule System", "Pathfinder First Edition")], "Pathfinder 1E")
    ])
    func paizoPathfinderInfiniteWithoutAnEditionIsSecondEdition(
        name: String, filters: [(String, String)], brand: String
    ) throws {
        let item = try decoded(FakeDriveThru.item(orderProductID: "1", productID: "2", name: name, filters: filters))
        let metadata = DriveThruMapping.metadata(item: item, product: nil, endpoints: .standard)

        #expect(metadata.brand == brand)
    }

    @Test func thirdPartyPathfinderInfiniteKeepsTheTitleRules() throws {
        let record = FakeDriveThru.item(orderProductID: "1", productID: "2", name: "Goblin Tales (Pathfinder Infinite)",
                                        publisherID: 9_999)
        let metadata = DriveThruMapping.metadata(item: try decoded(record), product: nil, endpoints: .standard)

        #expect(metadata.brand.isEmpty)
    }

    @Test func productWithoutDetailsIsDescribedFromTheListing() throws {
        let item = try decoded(FakeDriveThru.item(orderProductID: "1", productID: "2", name: "Withdrawn | PDF"))
        let metadata = DriveThruMapping.metadata(item: item, product: nil, endpoints: .standard)
        #expect(metadata.name == "Withdrawn")
        #expect(metadata.coverURL == "https://api.drivethrurpg.com/images/5549/2.webp")
    }

    @Test func htmlBecomesPlainText() {
        #expect(HTMLText.plain("<div>One</div>\n\n\n<div>Two &lt;3&gt; &amp;lt;</div>") == "One\n\nTwo <3> &lt;")
    }
}

@Suite struct DriveThruSKUResolverTests {
    private let http = StubHTTPClient()
    private var resolver: DriveThruSKUResolver { DriveThruSKUResolver(storefront: StorefrontClient(http: http)) }
    private let cheliax = "Pathfinder Lost Omens: Cheliax, Infernal Inheritance"

    private func item(_ name: String, publisherID: Int = 5_549) throws -> DriveThruOrderProduct {
        try DriveThruJSON.decode(DriveThruOrderProduct.self, from: Fixtures.jsonData(
            FakeDriveThru.item(orderProductID: "1", productID: "587993", name: name, publisherID: publisherID)
        ))
    }

    private func product(sku: String) throws -> DriveThruProductRecord {
        let record = FakeDriveThru.product(sku: sku, name: "X")
        return try DriveThruJSON.decode(DriveThruProductRecord.self, from: Fixtures.jsonData(record))
    }

    @Test func givenPaizoSKUIsUsed() async throws {
        let given = try product(sku: "pzo12001e")
        let sku = await resolver.paizoSKU(for: try item("Pathfinder Player Core"), product: given)
        #expect(sku == "PZO12001E")
        #expect(http.requests.isEmpty)
    }

    @Test func missingSKUIsFoundByNameInThePaizoStore() async throws {
        FakeDriveThru(http: http).installStorefront(searches: [cheliax: [
            ("PZO13010", "Pathfinder Lost Omens Cheliax, Infernal Inheritance"),
            ("PZO13011E", "Pathfinder Lost Omens Cheliax, Infernal Inheritance Map Archive PDF"),
            ("PZO13010E", "Pathfinder Lost Omens Cheliax, Infernal Inheritance PDF")
        ]])

        #expect(await resolver.paizoSKU(for: try item(cheliax), product: try product(sku: "")) == "PZO13010E")
    }

    @Test func nameWithoutTheGamesNameStillMatches() async throws {
        let name = "Lost Omens: Cheliax, Infernal Inheritance | PDF"
        FakeDriveThru(http: http).installStorefront(searches: ["Lost Omens: Cheliax, Infernal Inheritance": [
            ("PZO13010E", "Pathfinder Lost Omens Cheliax, Infernal Inheritance PDF")
        ]])

        #expect(await resolver.paizoSKU(for: try item(name), product: nil) == "PZO13010E")
    }

    @Test func otherPublishersAndInfiniteTitlesAreNotSearched() async throws {
        #expect(await resolver.paizoSKU(for: try item("Hex Crawl Kit", publisherID: 77), product: nil) == "")
        #expect(await resolver.paizoSKU(for: try item("Witches+ (Pathfinder Infinite)"), product: nil) == "")
        #expect(http.requests.isEmpty)
    }

    @Test func searchWithoutAMatchingPDFGivesNone() async throws {
        FakeDriveThru(http: http).installStorefront(searches: [cheliax: [("PZO13010", cheliax)]])
        #expect(await resolver.paizoSKU(for: try item(cheliax), product: nil) == "")
    }

    @Test func unreachableStoreIsAskedAgainLater() async throws {
        #expect(await resolver.paizoSKU(for: try item(cheliax), product: nil) == nil)
    }
}
