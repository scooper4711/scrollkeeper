import Foundation
import ScrollkeeperFiles
import Testing
@testable import ScrollkeeperKit

/// What the user entered survives a file this version can't read, in whole or in part (#169).
@MainActor
@Suite struct KeptUserDataTests {
    private let harness = StoreHarness()
    private let damaged = Data(#"{"PZO1E":["Played"#.utf8)
    /// As a later version would store it: a type this one doesn't know on one title, a known one on another.
    private let laterChoices = Data("""
    {"PZO1E":{"gameSystem":"starfinder2","productLine":"hologram"},"PZO2E":{"productLine":"cards"}}
    """.utf8)
    private let laterChoice = #""PZO1E":{"gameSystem":"starfinder2","productLine":"hologram"}"#

    @Test func aTypeFromALaterVersionLeavesTheOtherChoicesReadable() async throws {
        try harness.write(laterChoices, to: "choices.json")

        let store = await harness.makeSyncedStore()

        let title = try #require(store.item(id: "PZO1E"))
        #expect(title.classification.gameSystem == .starfinder2)
        #expect(title.classification.productLine == title.automaticClassification.productLine)
        #expect(store.item(id: "PZO2E")?.classification.productLine == .cards)
    }

    @Test func aTypeFromALaterVersionIsStoredUnchangedWhenAnotherTitleChanges() async throws {
        try harness.write(laterChoices, to: "choices.json")
        let store = await harness.makeSyncedStore()

        store.setProductLine(.fiction, for: "PZO2E")
        await store.waitUntilIdle()

        #expect(try harness.text(of: "choices.json") == "{\(laterChoice),\"PZO2E\":{\"productLine\":\"fiction\"}}")
    }

    /// A key this version doesn't know is read as a game's name, and must be stored as the same text.
    @Test func aGameFromALaterVersionIsStoredUnchangedWhenAnotherTitleChanges() async throws {
        let laterGame = #""PZO1E":{"gameSystem":"starfinder3"}"#
        try harness.write(Data("{\(laterGame)}".utf8), to: "choices.json")
        let store = await harness.makeSyncedStore()

        store.setProductLine(.fiction, for: "PZO2E")
        await store.waitUntilIdle()

        #expect(try harness.text(of: "choices.json") == "{\(laterGame),\"PZO2E\":{\"productLine\":\"fiction\"}}")
    }

    @Test func aTypeFromALaterVersionStaysWhenTheGameChangesAndGoesWhenATypeIsChosen() async throws {
        try harness.write(laterChoices, to: "choices.json")
        let store = await harness.makeSyncedStore()

        store.setGameSystem(.starfinder1, for: "PZO1E")
        await store.waitUntilIdle()
        #expect(try harness.text(of: "choices.json").contains(#""starfinder1","productLine":"hologram""#))

        store.setProductLine(.fiction, for: "PZO1E")
        await store.waitUntilIdle()
        #expect(try harness.text(of: "choices.json").contains(#""starfinder1","productLine":"fiction""#))
    }

    @Test func aLaunchWithAFinderTagToImportLeavesUnreadableTagsAsTheyAre() async throws {
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "PZO1E"))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.download(target)
        await store.waitForDownloads()
        try FinderTagger().setTags(["From Finder"], on: target.localURL)
        try harness.write(damaged, to: "userdata.json")

        _ = await harness.makeSyncedStore()

        #expect(try harness.data(of: "userdata.json") == damaged)
    }

    @Test func aChangedTagLeavesUnreadableTagsAsTheyAre() async throws {
        try harness.write(damaged, to: "userdata.json")
        let store = await harness.makeSyncedStore()

        store.addTag("New", to: "PZO1E")
        await store.waitUntilIdle()

        #expect(try harness.data(of: "userdata.json") == damaged)
        #expect(store.item(id: "PZO1E")?.tags == [], "a tag that isn't stored looks as if it were")
    }

    @Test func aChosenTypeLeavesUnreadableChoicesAsTheyAre() async throws {
        try harness.write(damaged, to: "choices.json")
        let store = await harness.makeSyncedStore()

        store.setProductLine(.fiction, for: "PZO1E")
        await store.waitUntilIdle()

        #expect(try harness.data(of: "choices.json") == damaged)
        #expect(store.item(id: "PZO1E")?.choice.isEmpty == true, "a type that isn't stored looks as if it were")
    }
}

private extension StoreHarness {
    func write(_ data: Data, to name: String) throws {
        try FileManager.default.createDirectory(at: environment.dataDirectory, withIntermediateDirectories: true)
        try data.write(to: environment.dataDirectory.appending(path: name))
    }

    func data(of name: String) throws -> Data {
        try Data(contentsOf: environment.dataDirectory.appending(path: name))
    }

    func text(of name: String) throws -> String {
        String(bytes: try data(of: name), encoding: .utf8) ?? ""
    }
}
