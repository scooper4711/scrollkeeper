import Foundation
@testable import ScrollkeeperKit
import Testing

/// A file downloaded under a placeholder name keeps counting as downloaded once the edition is renamed (#40).
@Suite struct PlaceholderFileRenameTests {
    private let original = [
        Fixtures.entitlement("Accidental duplicate package - disregard", sku: "PZO22001E", file: "PZO22001E.pdf",
                             productName: "Starfinder Player Core PDF")
    ]

    /// A library folder of its own, holding the title's folder.
    private struct Library {
        let root: URL
        let locator: FileLocator
        let item: LibraryTitle
        var oldFile: URL { locator.folder(for: item).appending(path: "Accidental duplicate package - disregard.pdf") }
    }

    private func makeLibrary() throws -> Library {
        let root = FileManager.default.temporaryDirectory.appending(path: "PlaceholderRename-\(UUID().uuidString)")
        let locator = FileLocator(root: root)
        let item = try #require(EntitlementGrouper().makeItems(from: CatalogSnapshot(entitlements: original)).first)
        try FileManager.default.createDirectory(at: locator.folder(for: item), withIntermediateDirectories: true)
        return Library(root: root, locator: locator, item: item)
    }

    @Test func aFileSavedUnderThePlaceholderNameMovesToTheEditionsName() throws {
        let library = try makeLibrary()
        defer { try? FileManager.default.removeItem(at: library.root) }
        try Data("book".utf8).write(to: library.oldFile)

        let moves = PlaceholderFileRenames.moves(for: [library.item], original: original, locator: library.locator)
        #expect(PlaceholderFileRenames.perform(moves) == 1)

        let target = library.locator.target(for: library.item.editions[0], in: library.item)
        #expect(target.localURL.lastPathComponent == "Starfinder Player Core PDF - Single File.pdf")
        #expect(library.locator.isDownloaded(target))
        #expect(!FileManager.default.fileExists(atPath: library.oldFile.path))
    }

    @Test func aFileAlreadyUnderTheNewNameIsNeverReplaced() throws {
        let library = try makeLibrary()
        defer { try? FileManager.default.removeItem(at: library.root) }
        try Data("old".utf8).write(to: library.oldFile)
        try Data("new".utf8).write(to: library.locator.target(for: library.item.editions[0], in: library.item).localURL)

        #expect(PlaceholderFileRenames.moves(for: [library.item], original: original, locator: library.locator).isEmpty)
    }
}
