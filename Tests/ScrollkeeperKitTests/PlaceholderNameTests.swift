import Foundation
@testable import ScrollkeeperKit
import Testing

@Suite struct PlaceholderNameTests {
    private let grouper = EntitlementGrouper()
    private let codex = "PZO13007E"

    @Test(arguments: [
        ("Test", true), (" test ", true), ("Accidental duplicate package - disregard", true),
        ("Do not use", true), ("Placeholder", true),
        ("Starfinder Player Core PDF - File per Chapter", false), ("Pathfinder Test of Ages", false),
        ("Testament of Fire", false)
    ])
    func recognizesPlaceholderNames(name: String, isPlaceholder: Bool) {
        #expect(PlaceholderNames.isPlaceholder(name) == isPlaceholder)
    }

    @Test func loneSingleFileIsNamedFromTheProduct() {
        let entitlements = [
            Fixtures.entitlement("Accidental duplicate package - disregard", sku: "PZO22001E", file: "PZO22001E.pdf",
                                 productName: "Starfinder Player Core PDF"),
            Fixtures.entitlement("Starfinder Player Core PDF - File per Chapter", sku: "PZO22001E", file: "c.zip",
                                 productName: "Starfinder Player Core PDF")
        ]
        let item = grouper.makeItems(from: CatalogSnapshot(entitlements: entitlements))[0]
        #expect(item.title == "Starfinder Player Core")
        #expect(item.editions.map(\.label) == ["Single File", "File per Chapter"])
        #expect(item.editions[0].entitlement.displayName == "Starfinder Player Core PDF - Single File")
    }

    @Test func placeholderBesideANamedTwinTakesItsNameAndPackage() {
        let item = grouper.makeItems(from: CatalogSnapshot(entitlements: codexTwins()))[0]
        let names = item.editions.map(\.entitlement.displayName)
        #expect(names.contains("Pathfinder Lost Omens Draconic Codex PDF - Single File (pkg-Test)"))
        #expect(names.contains("Pathfinder Lost Omens Draconic Codex PDF - Single File "))
        #expect(Set(item.editions.map(\.label)) == ["Single File", "Single File (pkg-Test)"])
    }

    /// The name is the file's path, so an update from Paizo must not change it (Maud's review).
    @Test func anUpdateKeepsTheRenamedEditionsPath() throws {
        let locator = FileLocator(root: URL(filePath: "/Library"))
        func path(_ entitlements: [Entitlement]) throws -> URL {
            let item = try #require(grouper.makeItems(from: CatalogSnapshot(entitlements: entitlements)).first)
            let edition = try #require(item.editions.first { $0.entitlement.packageID == "pkg-Test" })
            return locator.target(for: edition, in: item).localURL
        }
        var updated = codexTwins()
        updated[0].dateUpdated = Date(timeIntervalSince1970: 2_000_000_000)
        #expect(try path(updated) == path(codexTwins()))
    }

    private func codexTwins() -> [Entitlement] {
        [
            Fixtures.entitlement("Test", sku: codex, file: "PZO13007E.pdf",
                                 productName: "Pathfinder Lost Omens Draconic Codex PDF"),
            Fixtures.entitlement("Pathfinder Lost Omens Draconic Codex PDF - Single File ", sku: codex,
                                 file: "x-PZO13007E.pdf", productName: "Pathfinder Lost Omens Draconic Codex PDF")
        ]
    }

    @Test func archivesOnlyTakeTheNameOfArchivesWithTheSameNumberOfFiles() {
        var test = Fixtures.entitlement("Test", sku: codex, file: "a.zip", productName: "Some Book PDF")
        test.assetCount = 21
        let maps = Fixtures.entitlement("Some Book PDF - Maps", sku: codex, file: "m.zip", productName: "Some Book PDF")
        let item = grouper.makeItems(from: CatalogSnapshot(entitlements: [test, maps]))[0]
        #expect(item.editions.map(\.entitlement.displayName).contains("Some Book PDF"))
    }

    @Test func undatedTwinsAreToldApartByPackage() {
        let test = Fixtures.entitlement("Test", sku: codex, file: "a.pdf", productName: "Some Book PDF")
        let named = Fixtures.entitlement("Some Book PDF - Single File", sku: codex, file: "b.pdf",
                                         productName: "Some Book PDF")
        let names = grouper.makeItems(from: CatalogSnapshot(entitlements: [test, named]))[0].editions
            .map(\.entitlement.displayName)
        #expect(names.contains("Some Book PDF - Single File (pkg-Test)"))
    }

    @Test func placeholderWithoutAProductNameIsLeftAlone() {
        let entitlement = Fixtures.entitlement("Test", sku: codex)
        #expect(PlaceholderNames.repairing([entitlement]) == [entitlement])
    }

    /// Only the two products where Stephen met such names are repaired (#40): no other book is renamed by a guess.
    @Test func placeholdersOfOtherProductsAreLeftAlone() {
        let test = Fixtures.entitlement("Test", sku: "PZO9999E", file: "a.pdf", productName: "Some Book PDF")
        #expect(PlaceholderNames.repairing([test]) == [test])
    }
}
