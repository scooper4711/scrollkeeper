import Foundation
import ScrollkeeperFiles
import Testing

/// The stored owner of a list, in the form Scrollkeeper for Android shares (#185).
@Suite struct LibraryOwnersTests {
    private static let hash = "46b06dcd1ce7d8bdf29ce2677575bd21fd7b3879416d5b810dcc78b77e932b02"
    private let directory = TemporaryDirectory()
    private var file: URL { directory.url.appending(path: LibraryOwners.fileName) }

    @Test(arguments: ["player@example.com", "  Player@Example.COM\n"])
    func anAddressGivesTheSameOwnerHoweverItIsTyped(email: String) {
        #expect(LibraryOwners.owner(email: email) == Self.hash)
    }

    @Test func theFileHoldsTheHashByStore() throws {
        var owners = LibraryOwners(directory: directory.url.appending(path: "new"))
        #expect(owners.owner(of: "paizo") == nil)

        try owners.setOwner(Self.hash, of: "paizo")

        let written = directory.url.appending(path: "new/libraryOwners.json")
        #expect(try String(contentsOf: written, encoding: .utf8) == "{\"paizo\":\"\(Self.hash)\"}")
        #expect(try written.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(LibraryOwners(directory: directory.url.appending(path: "new")).owner(of: "paizo") == Self.hash)
    }

    @Test func aListIsUsableOnlyByItsOwner() throws {
        var owners = LibraryOwners(directory: directory.url)
        #expect(owners.isList(of: "paizo", usableBy: Self.hash), "a list without an owner")

        try owners.markList(of: "paizo", signedIn: Self.hash)
        try owners.markList(of: "paizo", signedIn: "another")
        #expect(owners.isList(of: "paizo", usableBy: Self.hash))
        #expect(!owners.isList(of: "paizo", usableBy: "another"))
        #expect(owners.isList(of: "paizo", usableBy: nil))

        try owners.markList(of: "other", signedIn: nil)
        #expect(!owners.isList(of: "other", usableBy: Self.hash))
    }

    @Test func aDamagedFileCountsAsMissing() throws {
        try Data("not JSON".utf8).write(to: file)

        #expect(LibraryOwners(directory: directory.url).owner(of: "paizo") == nil)
    }

    @Test func anOwnerThatCannotBeWrittenIsNotTaken() throws {
        var owners = LibraryOwners(directory: directory.url)
        try owners.setOwner(Self.hash, of: "paizo")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)

        #expect(throws: (any Error).self) { try owners.setOwner(LibraryOwners.nobody, of: "paizo") }

        #expect(owners.owner(of: "paizo") == Self.hash)
    }
}
