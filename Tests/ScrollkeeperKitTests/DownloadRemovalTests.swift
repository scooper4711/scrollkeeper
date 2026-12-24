import Foundation
import ScrollkeeperFiles
import Testing

/// Old downloads go to the Trash, and at every step that can fail both the old and the new files are still there.
@Suite struct DownloadRemovalTests {
    private let directory = TemporaryDirectory()
    private let trash = FakeTrash()
    private var library: URL { directory.url.appending(path: "Library") }
    private var book: URL { library.appending(path: "Book", directoryHint: .isDirectory) }
    private var update: URL { library.appending(path: ".Book.unpacking", directoryHint: .isDirectory) }

    @Test func theOldFolderGoesToTheTrashWithTheUsersFiles() throws {
        try write(["One.pdf": "old", "Notes.txt": "mine", "Maps/Mine.txt": "mine too"], to: book)
        try write(["One.pdf": "new"], to: update)

        let replacement = try trash.removal.replace(book, with: update)

        #expect(replacement == .trashed(missingFiles: 2))
        #expect(library.textFiles() == ["Book/One.pdf": "new"])
        #expect(trash.contents == [
            "Book (old)/One.pdf": "old", "Book (old)/Notes.txt": "mine", "Book (old)/Maps/Mine.txt": "mine too"
        ])
    }

    @Test func filesOfTheSystemAreNotCounted() throws {
        try write(["One.pdf": "old", ".DS_Store": "", "Maps/._Two.pdf": ""], to: book)
        try write(["One.pdf": "new"], to: update)
        #expect(try trash.removal.replace(book, with: update) == .complete)
    }

    @Test func withoutATrashTheUsersFilesMoveIntoTheNewFolder() throws {
        trash.isMissing = true
        try write(["One.pdf": "old", "Notes.txt": "mine", "Maps/Mine.txt": "mine too"], to: book)
        try write(["One.pdf": "new", "Maps/Two.pdf": "new"], to: update)

        #expect(try trash.removal.replace(book, with: update) == .complete)

        #expect(library.textFiles() == [
            "Book/One.pdf": "new", "Book/Maps/Two.pdf": "new", "Book/Notes.txt": "mine",
            "Book/Maps/Mine.txt": "mine too"
        ])
    }

    @Test func aFileThatCannotMoveKeepsTheOldFolder() throws {
        trash.isMissing = true
        try write(["One.pdf": "old", "Maps/Mine.txt": "mine"], to: book)
        // The new download has a file where the old one had a folder.
        try write(["One.pdf": "new", "Maps": "a file"], to: update)

        #expect(try trash.removal.replace(book, with: update) == .kept(name: "Book (old)"))

        #expect(library.textFiles() == [
            "Book/One.pdf": "new", "Book/Maps": "a file",
            "Book (old)/One.pdf": "old", "Book (old)/Maps/Mine.txt": "mine"
        ])
    }

    @Test func aNewDownloadThatCannotMoveInLeavesTheOldOne() throws {
        try write(["One.pdf": "old", "Notes.txt": "mine"], to: book)

        #expect(throws: CocoaError.self) { try trash.removal.replace(book, with: update) }

        #expect(library.textFiles() == ["Book/One.pdf": "old", "Book/Notes.txt": "mine"])
        #expect(trash.contents.isEmpty)
    }

    @Test func anOlderFolderKeptEarlierIsNotTouched() throws {
        try write(["Mine.txt": "kept"], to: library.appending(path: "Book (old)"))
        try write(["One.pdf": "old"], to: book)
        try write(["One.pdf": "new"], to: update)

        try trash.removal.replace(book, with: update)

        #expect(library.textFiles() == ["Book/One.pdf": "new", "Book (old)/Mine.txt": "kept"])
        #expect(trash.contents == ["Book (old 2)/One.pdf": "old"])
    }

    @Test(arguments: [false, true]) func aSingleFileIsReplaced(isTrashMissing: Bool) throws {
        trash.isMissing = isTrashMissing
        try write(["Vol. 2.pdf": "with my notes", "Vol. 2.pdf.download": "new"], to: library)

        let replacement = try trash.removal.replace(library.appending(path: "Vol. 2.pdf"),
                                                    with: library.appending(path: "Vol. 2.pdf.download"))

        #expect(replacement == .complete)
        #expect(library.textFiles() == ["Vol. 2.pdf": "new"])
        #expect(trash.contents == (isTrashMissing ? [:] : ["Vol. 2 (old).pdf": "with my notes"]))
    }

    @Test func whereOnlyTheAppHasFilesTheOldOnesGoForGood() throws {
        try write(["One.pdf": "old", "Two.pdf": "old"], to: book)
        try write(["One.pdf": "new"], to: update)
        let removal = DownloadRemoval(moveToTrash: nil)

        #expect(try removal.replace(book, with: update) == .complete)
        #expect(library.textFiles() == ["Book/One.pdf": "new"])
        try removal.remove(book)
        #expect(library.textFiles().isEmpty)
    }

    @Test func removingWithoutATrashThrowsAndKeepsEverything() throws {
        trash.isMissing = true
        try write(["One.pdf": "old"], to: book)

        #expect(throws: CocoaError.self) { try trash.removal.remove(book) }

        #expect(library.textFiles() == ["Book/One.pdf": "old"])
        // Something already gone, for example thrown away in Finder, needs no Trash.
        try trash.removal.remove(library.appending(path: "Gone"))
    }

    private func write(_ files: [String: String], to folder: URL) throws {
        for (path, text) in files {
            let file = folder.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
    }
}
