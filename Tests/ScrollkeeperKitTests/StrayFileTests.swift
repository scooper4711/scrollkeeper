import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import Testing

/// A file the user put beside a download, or into its unpacked folder, is the user's (#187).
@MainActor
@Suite(.timeLimit(.minutes(1))) struct StrayFileTests {
    private let harness = StoreHarness()

    /// Update and Download Again both call `download`.
    @Test func downloadingAgainPutsTheUsersFileInTheTrashAndSaysSo() async throws {
        let (store, target) = try await unpackedDownload()
        try addFile(in: target.localURL)

        store.download(target)
        await store.waitForDownloads()

        #expect(target.localURL.textFiles() == ["One.pdf": "%PDF-1"])
        #expect(harness.trash.contents["\(target.localURL.lastPathComponent) (old)/My notes.txt"] == "mine")
        #expect(store.trashNotices.map(\.reason) == [.replaced(.trashed(missingFiles: 1))])
    }

    @Test func downloadingAgainWithoutFilesOfTheUserSaysNothing() async throws {
        let (store, target) = try await unpackedDownload()
        store.download(target)
        await store.waitForDownloads()
        #expect(harness.trash.contents.count == 1)
        #expect(store.trashNotices.isEmpty)
    }

    @Test func aDamagedDownloadLeavesTheOldOneAlone() async throws {
        let (store, target) = try await unpackedDownload()
        try addFile(in: target.localURL)
        harness.paizo.http.on("https://s3.example/signed", data: Data("not a zip".utf8))

        store.download(target)
        await store.waitForDownloads()

        #expect(target.localURL.textFiles() == ["One.pdf": "%PDF-1", "My notes.txt": "mine"])
        #expect(harness.trash.contents.isEmpty)
    }

    @Test func deletingPutsTheFolderInTheTrash() async throws {
        let (store, target) = try await unpackedDownload()
        try addFile(in: target.localURL)

        store.deleteDownload(target)

        #expect(!store.isDownloaded(target))
        #expect(store.downloadedItemIDs.isEmpty)
        #expect(harness.trash.contents["\(target.localURL.lastPathComponent)/My notes.txt"] == "mine")
        #expect(store.trashNotices.map(\.reason) == [.deleted])
        let notice = try #require(store.trashNotices.first)
        store.dismiss(notice)
        #expect(store.trashNotices.isEmpty)
    }

    @Test func withoutATrashNothingGoesBeforeTheUserAgrees() async throws {
        let (store, target) = try await unpackedDownload()
        try addFile(in: target.localURL)
        harness.trash.isMissing = true

        store.deleteDownload(target)

        #expect(store.undeletedDownload?.target == target)
        #expect(store.undeletedDownload?.failure.canGoForGood == true)
        #expect(store.undeletedDownload?.failure.reason == "The disk it is on has no Trash.")
        #expect(target.localURL.textFiles() == ["One.pdf": "%PDF-1", "My notes.txt": "mine"])

        // Cancel only closes the question.
        store.undeletedDownload = nil
        #expect(store.isDownloaded(target))
        #expect(store.downloadedItemIDs == [target.itemID])
        #expect(store.trashNotices.isEmpty)

        store.deleteDownloadForGood(target)
        #expect(!store.isDownloaded(target))
        #expect(store.downloadedItemIDs.isEmpty && store.undeletedDownload == nil)
    }

    @Test func theQuestionGivesAnotherReasonThanAMissingTrash() async throws {
        let refused = CocoaError(.fileWriteNoPermission)
        harness.removal = DownloadRemoval { _ in throw refused }
        let (store, target) = try await unpackedDownload()

        store.deleteDownload(target)

        let failure = try #require(store.undeletedDownload?.failure)
        #expect(failure.canGoForGood && failure.reason == refused.localizedDescription)
        #expect(!failure.message.contains("no Trash") && failure.message.contains("you can't undo it"))
        #expect(store.isDownloaded(target))
    }

    /// Also Delete Download on an iPad, which has no Trash to try first.
    @Test(arguments: [true, false]) func aDownloadThatCanNotBeDeletedIsSaidAndStays(forGood: Bool) async throws {
        harness.removal = .forGood
        let (store, target) = try await unpackedDownload()
        let title = target.localURL.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: title.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: target.localURL.path)
        defer {
            for folder in [title, target.localURL] {
                try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            }
        }

        if forGood { store.deleteDownloadForGood(target) } else { store.deleteDownload(target) }

        let failure = try #require(store.undeletedDownload?.failure)
        #expect(!failure.canGoForGood && !failure.message.contains("for good"))
        #expect(failure.message.contains(failure.name) && failure.message.contains(failure.reason))
        #expect(store.isDownloaded(target) && store.downloadedItemIDs == [target.itemID])
    }

    @Test func aFileBesideTheUnpackedFolderStaysInPlace() async throws {
        let (store, target) = try await unpackedDownload()
        let title = target.localURL.deletingLastPathComponent()
        try addFile(in: title)

        store.download(target)
        await store.waitForDownloads()
        store.deleteDownload(target)

        #expect(!store.isDownloaded(target))
        #expect(title.textFiles() == ["My notes.txt": "mine"])
    }

    @Test func theDemoLeavesTheUsersTrashAlone() {
        #expect(!LibraryStore(environment: .demo()).deletesToTrash)
        #expect(harness.makeStore().deletesToTrash)
    }

    /// The save panel has asked about replacing it, and the sandbox lets the app write only that one file.
    @Test func aFileSavedElsewhereIsReplacedWithoutTheTrash() async throws {
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "PZO2E"))
        let destination = harness.directory.url.appending(path: "Desktop/Map.pdf")
        for _ in 1...2 {
            store.export(item.editions[0], of: item, to: destination)
            await store.waitForDownloads()
        }
        #expect(FileManager.default.fileExists(atPath: destination.path))
        #expect(harness.trash.contents.isEmpty)
    }

    @Test(arguments: [
        (TrashNotice.Reason.deleted, "“Book” is in the Trash. Its space is free once you empty the Trash."),
        (.replaced(.trashed(missingFiles: 1)),
         "The Trash has a file from your old “Book” that the new download doesn't have."),
        (.replaced(.trashed(missingFiles: 3)),
         "The Trash has 3 files from your old “Book” that the new download doesn't have."),
        (.replaced(.kept(name: "Book (old)")),
         "Your old “Book” is still there, as “Book (old)”: not all of its files could move to the new one.")
    ]) func noticesSayWhatIsInTheTrash(reason: TrashNotice.Reason, text: String) {
        #expect(TrashNotice(name: "Book", reason: reason).text == text)
    }

    private func unpackedDownload() async throws -> (LibraryStore, DownloadTarget) {
        harness.paizo.http.on("https://s3.example/signed", data: try Fixtures.zipArchive(files: ["One.pdf": "%PDF-1"]))
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "PZO1E"))
        let unpacked = item.editions.first { $0.isUnpackedArchive }
        let target = store.locator.target(for: try #require(unpacked), in: item)
        store.download(target)
        await store.waitForDownloads()
        #expect(store.isDownloaded(target))
        #expect(store.trashNotices.isEmpty)
        return (store, target)
    }

    private func addFile(in folder: URL) throws {
        try Data("mine".utf8).write(to: folder.appending(path: "My notes.txt"))
    }
}
