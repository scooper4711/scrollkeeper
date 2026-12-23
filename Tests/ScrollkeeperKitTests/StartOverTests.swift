import Foundation
import Testing
@testable import ScrollkeeperKit

/// The notice about files that can't be read, and Start Over, which sets them aside (#169).
@MainActor
@Suite struct StartOverTests {
    private let harness = StoreHarness()
    private let damaged = Data("not JSON".utf8)

    private var folder: URL { harness.environment.dataDirectory }

    private func damage(_ files: UserDataFile...) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in files {
            try damaged.write(to: folder.appending(path: file.rawValue))
        }
    }

    @Test func missingFilesAreAnEmptyLibraryThatSaves() async {
        let store = await harness.makeSyncedStore()
        #expect(store.unreadableFiles.isEmpty && !store.showsUnreadableNotice)

        store.addTag("Played", to: "PZO1E")
        await store.waitUntilIdle()

        #expect(await harness.makeSyncedStore().item(id: "PZO1E")?.tags == ["Played"])
    }

    @Test func theUserHearsOfAnUnreadableFileAtLaunchAndWhenAChangeIsRefused() async throws {
        try damage(.tags)
        let store = await harness.makeSyncedStore()
        #expect(store.unreadableFiles == [.tags] && store.showsUnreadableNotice)

        store.showsUnreadableNotice = false
        store.setProductLine(.fiction, for: "PZO1E")
        #expect(!store.showsUnreadableNotice, "types can still be chosen")
        store.addTag("New", to: "PZO1E")

        #expect(store.showsUnreadableNotice)
    }

    @Test func startOverRenamesTheFilesAndSavesAgain() async throws {
        try damage(.tags, .choices)
        let taken = folder.appending(path: "userdata-unreadable-1.json")
        try Data("earlier".utf8).write(to: taken)
        let store = await harness.makeSyncedStore()

        await store.startOver()
        store.addTag("New", to: "PZO1E")
        store.setProductLine(.fiction, for: "PZO1E")
        await store.waitUntilIdle()

        #expect(store.unreadableFiles.isEmpty && !store.showsUnreadableNotice)
        #expect(try Data(contentsOf: taken) == Data("earlier".utf8))
        #expect(try Data(contentsOf: folder.appending(path: "userdata-unreadable-2.json")) == damaged)
        #expect(try Data(contentsOf: folder.appending(path: "choices-unreadable-1.json")) == damaged)
        let relaunched = await harness.makeSyncedStore()
        #expect(relaunched.item(id: "PZO1E")?.tags == ["New"])
        #expect(relaunched.item(id: "PZO1E")?.classification.productLine == .fiction)
    }

    @Test func aFileThatCannotBeRenamedKeepsTheNotice() async throws {
        try damage(.tags)
        let store = await harness.makeSyncedStore()
        try FileManager.default.removeItem(at: folder.appending(path: UserDataFile.tags.rawValue))

        await store.startOver()

        #expect(store.unreadableFiles == [.tags] && store.showsUnreadableNotice)
    }

    @Test func theRepositoryRefusesToSaveOverAnUnreadableFile() async throws {
        try damage(.tags)
        let repository = LibraryRepository(directory: folder)
        _ = await repository.load()

        await #expect(throws: UnreadableFileError.self) { try await repository.save(tags: ["PZO1E": ["New"]]) }

        #expect(try Data(contentsOf: folder.appending(path: UserDataFile.tags.rawValue)) == damaged)
    }
}
