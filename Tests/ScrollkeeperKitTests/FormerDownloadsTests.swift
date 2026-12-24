import Foundation
@testable import ScrollkeeperFiles
import Testing

/// `formerDownloads.json`: what replaced accounts left, and what of it may be offered for removal (#185).
struct FormerDownloadsTests {
    private let directory = TemporaryDirectory()
    private var root: URL { directory.url.appending(path: "Files", directoryHint: .isDirectory) }
    private var stored: URL { directory.url.appending(path: FormerDownloads.fileName) }
    private var former: FormerDownloads { FormerDownloads(directory: directory.url) }
    private let removal = DownloadRemoval(moveToTrash: nil)

    @Test func theFileIsWrittenAsTheAndroidAppReadsIt() throws {
        try former.note([DownloadedFile(path: "B/PDF.pdf", size: 7), DownloadedFile(path: "A/PDF.pdf", size: 5)],
                        from: "paizo", of: "first")

        let written = try JSONSerialization.jsonObject(with: Data(contentsOf: stored)) as? [[String: Any]]
        let entry = try #require(written?.first)
        #expect(written?.count == 1 && Set(entry.keys) == ["source", "owner", "files"])
        #expect(entry["source"] as? String == "paizo" && entry["owner"] as? String == "first")
        let files = try #require(entry["files"] as? [[String: Any]])
        #expect(files.map { $0["path"] as? String } == ["A/PDF.pdf", "B/PDF.pdf"])
        #expect(files.map { $0["size"] as? Int } == [5, 7])
        #expect(try stored.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func aFileIsInTheNewestEntryOnlyWithItsPresentSize() throws {
        try former.note([DownloadedFile(path: "Shared/PDF.pdf", size: 3), DownloadedFile(path: "Own/PDF.pdf", size: 4)],
                        from: "paizo", of: "first")
        try write("Shared/PDF.pdf", "shared")
        try write("Own/PDF.pdf", "mine")

        try former.note([DownloadedFile(path: "Shared/PDF.pdf", size: 6)], from: "paizo", of: "second")

        #expect(offered(to: "first") == ["Shared/PDF.pdf"])
        #expect(offered(to: "second") == ["Own/PDF.pdf"])
        #expect(offered(to: "third").sorted() == ["Own/PDF.pdf", "Shared/PDF.pdf"])
    }

    @Test func anAccountReplacedTwiceKeepsWhatItLeftBefore() throws {
        try write("Old/PDF.pdf", "old")
        try write("New/PDF.pdf", "newer")
        try former.note([DownloadedFile(path: "Old/PDF.pdf", size: 3)], from: "paizo", of: "first")
        try former.note([DownloadedFile(path: "New/PDF.pdf", size: 5)], from: "paizo", of: "first")

        #expect(offered(to: "second") == ["New/PDF.pdf", "Old/PDF.pdf"])
    }

    @Test func aFileThatChangedOrIsGoneIsNotOffered() throws {
        try write("Kept/PDF.pdf", "same")
        try write("Annotated/PDF.pdf", "with the user's notes")
        try former.note(["Kept", "Annotated", "Gone"].map { DownloadedFile(path: $0 + "/PDF.pdf", size: 4) },
                        from: "paizo", of: "first")

        #expect(offered(to: "second") == ["Kept/PDF.pdf"])
    }

    @Test(arguments: ["../outside.pdf", "Title/../../outside.pdf", "/outside.pdf", "", "Title//PDF.pdf", "./x.pdf"])
    func aPathThatLeavesTheFolderIsNeitherOfferedNorRemoved(path: String) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let outside = directory.url.appending(path: "outside.pdf")
        try Data("four".utf8).write(to: outside)
        let file = DownloadedFile(path: path, size: 4)
        try former.note([file], from: "paizo", of: "first")

        #expect(offered(to: "second").isEmpty)
        #expect(former.all(with: [], below: root).isEmpty)
        #expect(former.remove([file], below: root, by: removal) == [file])
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    /// The disk takes these for one file, so removing the one would remove the other.
    @Test(arguments: [("Player Core/PDF.pdf", "player core/pdf.pdf"), ("Caf\u{E9}/PDF.pdf", "Cafe\u{301}/PDF.pdf"),
                      ("Book/Maps", "Book/Maps/One.pdf"), ("Book/Maps/One.pdf", "Book/Maps")])
    func aFileOfThePresentLibraryIsNeverOffered(former left: String, present: String) throws {
        try write(left.hasSuffix(".pdf") ? left : left + "/One.pdf", "four")
        try former.note([DownloadedFile(path: left, size: 4)], from: "paizo", of: "first")

        #expect(offered(to: "second", present: [present]).isEmpty)
        #expect(offered(to: "second") == [left])
    }

    @Test func removingTakesTheFileAndItsEmptyFolderAndNothingElse() throws {
        try write("Alone/PDF.pdf", "four")
        try write("Alone/.DS_Store", "Finder's")
        try write("Shared/.DS_Store", "Finder's")
        try write("Shared/PDF.pdf", "four")
        try write("Shared/Notes.txt", "the user's own")
        let files = ["Alone", "Shared"].map { DownloadedFile(path: $0 + "/PDF.pdf", size: 4) }
        try former.note(files, from: "paizo", of: "first")

        #expect(former.remove(files, below: root, by: removal).isEmpty)

        let left = try FileManager.default.subpathsOfDirectory(atPath: root.path)
        #expect(left.sorted() == ["Shared", "Shared/.DS_Store", "Shared/Notes.txt"])
        #expect(!FileManager.default.fileExists(atPath: stored.path))
    }

    @Test func whatCanNotBeRemovedStaysOnOffer() throws {
        struct NoTrash: Error {}
        try write("Book/PDF.pdf", "four")
        let file = DownloadedFile(path: "Book/PDF.pdf", size: 4)
        try former.note([file], from: "paizo", of: "first")

        #expect(former.remove([file], below: root, by: DownloadRemoval { _ in throw NoTrash() }) == [file])

        #expect(offered(to: "second") == ["Book/PDF.pdf"])
    }

    @Test func forgettingTheOwnersKeepsTheFiles() throws {
        try write("A/PDF.pdf", "four")
        try write("B/PDF.pdf", "four")
        try former.note([DownloadedFile(path: "A/PDF.pdf", size: 4)], from: "paizo", of: "first")
        try former.note([DownloadedFile(path: "B/PDF.pdf", size: 4)], from: "paizo", of: "second")

        try former.forgetOwners()

        #expect(offered(to: "first") == ["A/PDF.pdf", "B/PDF.pdf"])
        let text = try String(contentsOf: stored, encoding: .utf8)
        #expect(!text.contains("first") && !text.contains("second"))
    }

    @Test func anUnreadableFileCountsAsMissing() throws {
        try Data("{".utf8).write(to: stored)
        #expect(offered(to: "second").isEmpty)
    }

    /// An archive's size is that of its visible files; what macOS writes into a folder changes nothing.
    @Test func anUnpackedArchiveIsMeasuredByItsFiles() throws {
        try write("Book/Maps/One.pdf", "one")
        try write("Book/Maps/Two.pdf", "two!")
        try write("Book/Maps/.DS_Store", "hidden")
        let folder = root.appending(path: "Book/Maps")

        #expect(DownloadedFile.present(of: [folder, root.appending(path: "Book/None.pdf")], below: root)
            == [DownloadedFile(path: "Book/Maps", size: 7)])
    }

    @Test func theSummaryCountsAndMeasures() {
        #expect([DownloadedFile(path: "a", size: 2_000_000)].summary.hasPrefix("1 download ("))
        #expect([DownloadedFile(path: "a", size: 1), DownloadedFile(path: "b", size: 1)].summary
            .hasPrefix("2 downloads ("))
    }

    private func offered(to owner: String, present: [String] = []) -> [String] {
        former.offered(to: ["paizo": owner], present: present.map { root.appending(path: $0) }, below: root)
            .map(\.path)
    }

    private func write(_ path: String, _ text: String) throws {
        let file = root.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
}

/// Whose a full listing is when the store doesn't say: one package in common decides.
struct AccountComparisonTests {
    @Test func withoutKnownTitlesEveryPageIsTakenAtOnce() {
        var comparison = AccountComparison<Int>(known: [])
        #expect(comparison.take(1, listing: ["a"]) == [1])
        #expect(comparison.otherAccountsPages == nil)
    }

    @Test func pagesAreHeldUntilOneHasAPackageInCommon() {
        var comparison = AccountComparison<Int>(known: ["c"])
        #expect(comparison.take(1, listing: ["a"]).isEmpty)
        #expect(comparison.take(2, listing: ["b", "c"]) == [1, 2])
        #expect(comparison.take(3, listing: ["d"]) == [3])
        #expect(comparison.otherAccountsPages == nil)
    }

    @Test func aListingWithNothingInCommonIsAnotherAccounts() {
        var comparison = AccountComparison<Int>(known: ["c"])
        _ = comparison.take(1, listing: ["a"])
        #expect(comparison.otherAccountsPages == [1])
    }
}
