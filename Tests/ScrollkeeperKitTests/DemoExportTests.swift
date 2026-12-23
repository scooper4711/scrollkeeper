import Foundation
@testable import ScrollkeeperKit
import Testing

/// Hands the demo library to Scrollkeeper for Android, so its titles are typed once:
/// `EXPORT_DEMO_LIBRARY=<folder> swift test --filter exportsTheDemoLibrary` writes `demo-library.json` there.
@Suite struct DemoExportTests {
    private static let folder = ProcessInfo.processInfo.environment["EXPORT_DEMO_LIBRARY"]

    @Test func everyDemoTitleHasItsProduct() throws {
        let library = DemoLibraryFile.contents
        let records = try #require(library["records"] as? [[String: Any]])
        let products = try #require(library["products"] as? [String: [String: Any]])

        #expect(Set(records.compactMap { $0["ProvidedByProductSku"] as? String }) == Set(products.keys))
        #expect(products.count == DemoCatalog.titles.count)
        #expect(JSONSerialization.isValidJSONObject(library))
    }

    @Test(.enabled(if: folder != nil))
    func exportsTheDemoLibrary() throws {
        let folder = URL(filePath: try #require(Self.folder), directoryHint: .isDirectory)
        let data = try JSONSerialization.data(
            withJSONObject: DemoLibraryFile.contents, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
        try data.write(to: folder.appending(path: "demo-library.json"), options: .atomic)
    }
}

/// `records` as Paizo's library lists them, and what the storefront says about each product, by SKU.
private enum DemoLibraryFile {
    static var contents: [String: Any] {
        let products = DemoCatalog.titles.map { ($0.sku, DemoCatalog.product(sku: $0.sku) ?? [:]) }
        return ["records": DemoCatalog.records, "products": Dictionary(uniqueKeysWithValues: products)]
    }
}
