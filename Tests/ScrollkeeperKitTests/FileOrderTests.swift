import Foundation
@testable import ScrollkeeperKit
import Synchronization
import Testing

/// The files of a big zip: in the right order, without working out a name more than once.
@Suite struct FileOrderTests {
    private let directory = TemporaryDirectory()

    @Test func sortingLooksAtEachNameOnce() throws {
        let (locator, looks) = countingLocator()
        let (_, target) = try unpackedZip(in: locator)

        #expect(locator.files(in: target).count == 60)
        #expect(looks.count == 60)
    }

    @Test func askingWhatIsDownloadedSortsNothing() throws {
        let (locator, looks) = countingLocator()
        let (item, target) = try unpackedZip(in: locator)

        #expect(locator.downloadedItemIDs(among: [item]) == [item.id])
        #expect(locator.isDownloaded(target))
        #expect(locator.outdatedItemIDs(among: [item]).isEmpty)
        #expect(locator.downloadDate(of: target) != nil)
        #expect(looks.isEmpty)
    }

    @Test func numbersSortByValueAndExtrasComeLast() throws {
        let locator = FileLocator(root: directory.url)
        let (_, target) = try unpackedZip(in: locator)

        let names = locator.files(in: target).map(\.lastPathComponent)

        let isMap = { (number: Int) in number.isMultiple(of: 9) }
        #expect(names == (1...60).filter { !isMap($0) }.map { "Chapter \($0).pdf" }
            + (1...60).filter(isMap).map { "Chapter \($0) Maps.pdf" })
    }

    @Test func aFolderWithOnlyUnfinishedAndHiddenFilesIsNotDownloaded() throws {
        let locator = FileLocator(root: directory.url)
        let item = Self.item
        let target = locator.target(for: item.editions[0], in: item)
        for name in ["Chapter 1.pdf.download", ".DS_Store", "Empty/.keep"] {
            try write(target.localURL.appending(path: name))
        }

        #expect(!locator.isDownloaded(target))
        #expect(locator.files(in: target).isEmpty)
        #expect(locator.downloadedItemIDs(among: [item]).isEmpty)

        try write(target.localURL.appending(path: "Part 1/Chapter 1.pdf"))
        #expect(locator.isDownloaded(target))
        #expect(locator.downloadedItemIDs(among: [item]) == [item.id])
    }

    private static let item: LibraryTitle = {
        let name = "Sample Adventure PDF - File per Chapter"
        let entitlement = Fixtures.entitlement(name, sku: "PZO1E", file: "book.zip")
        return EntitlementGrouper().makeItems(from: CatalogSnapshot(entitlements: [entitlement]))[0]
    }()

    /// Sixty files, every ninth with maps, written in a mixed order.
    private func unpackedZip(in locator: FileLocator) throws -> (LibraryTitle, DownloadTarget) {
        let item = Self.item
        let target = locator.target(for: item.editions[0], in: item)
        try #require(target.isArchive)
        for number in (1...60).map({ $0 * 37 % 61 }) {
            let suffix = number.isMultiple(of: 9) ? " Maps" : ""
            try write(target.localURL.appending(path: "Chapter \(number)\(suffix).pdf"))
        }
        return (item, target)
    }

    private func countingLocator() -> (FileLocator, LookCounter) {
        let looks = LookCounter()
        var locator = FileLocator(root: directory.url)
        locator.isExtra = { file in
            looks.add()
            return FileLocator.isExtra(file)
        }
        return (locator, looks)
    }

    private func write(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
    }
}

private final class LookCounter: Sendable {
    private let looks = Mutex(0)

    var count: Int { looks.withLock { $0 } }
    var isEmpty: Bool { looks.withLock { $0 == 0 } }

    func add() {
        looks.withLock { $0 += 1 }
    }
}
