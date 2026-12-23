import Foundation
@testable import ScrollkeeperKit

/// A made-up library that uses every stored field, for `StoredFileTests`.
enum StoredFileSamples {
    static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "StoredFiles", directoryHint: .isDirectory)

    static let snapshot = CatalogSnapshot(
        entitlements: [everyField, withoutDates],
        metadata: ["PZO1E": product, "PZO3E": ProductMetadata(sku: "PZO3E")],
        tags: ["PZO1E": ["Gespielt", "Für später"], notInTheCatalog: ["Kept"]],
        choices: [
            "PZO1E": ClassificationChoice(gameSystem: .named("Été Noir"), productLine: .maps),
            "PZO2E": ClassificationChoice(productLine: .fiction),
            notInTheCatalog: ClassificationChoice(gameSystem: .starfinder2)
        ]
    )

    static var updateChecks: UpdateCheckLog {
        var log = UpdateCheckLog()
        log.lastChecked = ["pkg-1": withFraction, "pkg-2": wholeSecond]
        log.lastListing = wholeSecond
        return log
    }

    /// A title no longer in the catalog keeps what the user entered.
    private static let notInTheCatalog = "PZO9E"
    private static let wholeSecond = Date(timeIntervalSince1970: 1_731_059_121)
    private static let withFraction = Date(timeIntervalSince1970: 1_731_059_121.25)

    private static var everyField: Entitlement {
        var entitlement = Entitlement(packageID: "pkg-1", displayName: "Sample Rules PDF – Single File")
        entitlement.customerID = "1001"
        entitlement.providedBySKU = "PZO1E"
        entitlement.productSKUs = ["PZO1E", "PZO1"]
        entitlement.productName = "Sample Rules PDF"
        entitlement.productImageURLs = ["https://cdn.example/PZO1E.jpg"]
        entitlement.fileName = "rules.pdf"
        entitlement.filePath = "https://bucket.example/rules.pdf"
        entitlement.assetCount = 1
        entitlement.categoryPath = ["Pathfinder", "Rulebooks"]
        entitlement.dateGranted = wholeSecond
        entitlement.dateUpdated = withFraction
        entitlement.checksum = "0123456789abcdef"
        return entitlement
    }

    private static let withoutDates = Entitlement(packageID: "pkg-2", displayName: "Sample Map", source: .driveThruRPG)

    private static var product: ProductMetadata {
        var product = ProductMetadata(sku: "PZO1E")
        product.name = "Sample Rules PDF"
        product.storePath = "/sample-rules-pdf/"
        product.summary = "Rules for \"heroes\".\nWritten by A. Player."
        product.coverURL = "https://cdn.example/PZO1E.jpg"
        product.brand = "Pathfinder 2E"
        product.categoryPath = ["Pathfinder", "Rulebooks"]
        product.pageCount = 320
        product.author = "A. Player"
        product.startingLevel = "1-4"
        product.releaseDate = Date(timeIntervalSince1970: 1_719_403_200)
        return product
    }
}
