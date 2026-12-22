import Foundation
@testable import ScrollkeeperKit
import Testing

@Suite struct NamedGameTests {
    @Test func namesThatDifferInCaseOrSpacingAreOneGame() {
        let game = GameSystem.named("  Savage   Worlds ")

        #expect(game.label == "Savage Worlds")
        #expect(game == GameSystem.named("savage worlds"))
        #expect(!game.isKnown)
        #expect(game != .other)
    }

    @Test func aKnownGamesKeyOrLabelIsThatGame() {
        #expect(GameSystem.named("pathfinder 2e") == .pathfinder2)
        #expect(GameSystem.named("starfinder1") == .starfinder1)
        #expect(GameSystem.named("Other") == .other)
        #expect(GameSystem.named(" ") == .other)
    }

    @Test func knownGamesAreStoredByKeyAndOthersByName() throws {
        let games = [GameSystem.pathfinder2, .named("Vaesen")]
        let data = try JSONEncoder().encode(games)

        #expect(String(bytes: data, encoding: .utf8) == #"["pathfinder2","Vaesen"]"#)
        let decoded = try JSONDecoder().decode([GameSystem].self, from: data)
        #expect(decoded == games)
        #expect(decoded.map(\.label) == ["Pathfinder 2E", "Vaesen"])
    }

    @Test func gamesAreListedKnownFirstThenByNameWithOtherLast() {
        let games: [GameSystem] = [.other, .named("Vaesen"), .starfinder2, .named("alien RPG"), .pathfinder1]

        #expect(GameSystem.sorted(games + games).map(\.label)
            == ["Pathfinder 1E", "Starfinder 2E", "alien RPG", "Vaesen", "Other"])
    }
}

@Suite struct RuleSystemGameTests {
    private let classifier = Classifier()

    private func game(sku: String, brand: String, title: String = "Some Book") -> GameSystem {
        var metadata = ProductMetadata(sku: sku)
        metadata.brand = brand
        return classifier.classify(ClassificationInput(title: title, sku: sku, metadata: metadata)).gameSystem
    }

    @Test func aDriveThruRPGTitleTakesItsFirstRuleSystem() {
        #expect(game(sku: "dtrpg-1", brand: "Savage Worlds").label == "Savage Worlds")
        #expect(game(sku: "dtrpg-1", brand: "Year Zero Engine / Vaesen").label == "Year Zero Engine")
        #expect(game(sku: "dtrpg-1", brand: "").isKnown)
    }

    @Test func anotherGamesEditionIsNotPathfinders() {
        #expect(game(sku: "dtrpg-1", brand: "RuneQuest 2E").label == "RuneQuest 2E")
        #expect(game(sku: "dtrpg-1", brand: "Pathfinder 2E Core") == .pathfinder2)
        #expect(game(sku: "dtrpg-1", brand: "Starfinder 1E / Traveller 2E") == .starfinder1)
        #expect(game(sku: "dtrpg-1", brand: "Traveller 2E / Starfinder 1E") == .starfinder1)
        #expect(game(sku: "dtrpg-1", brand: "D&D 5E / Pathfinder 2E") == .pathfinder2)
        #expect(game(sku: "dtrpg-1", brand: "Pathfinder 2E / D&D 5E") == .pathfinder2)
    }

    @Test func theRuleSystemBeatsTheTitleUnlessItIsPaizos() {
        for brand in ["Savage Worlds", "Pathfinder / Savage Worlds", "Savage Worlds / Pathfinder"] {
            #expect(game(sku: "dtrpg-1", brand: brand, title: "Pathfinder for Savage Worlds").label == "Savage Worlds")
        }
        #expect(game(sku: "dtrpg-1", brand: "Pathfinder", title: "Second Edition Monsters") == .pathfinder2)
        #expect(game(sku: "dtrpg-1", brand: "Pathfinder", title: "Some Monsters") == .pathfinder1)
        #expect(game(sku: "dtrpg-1", brand: "Starfinder", title: "Some Ships") == .starfinder1)
    }

    @Test func aPaizoTitlesBrandIsNeverAGame() {
        #expect(game(sku: "PZO9999", brand: "Paizo Merchandise") == .other)
    }
}

@MainActor
@Suite struct TypedGameStoreTests {
    private let harness = StoreHarness()

    @Test func aTypedGameIsStoredAndOfferedForOtherTitles() async throws {
        let store = await harness.makeSyncedStore()

        store.setGameSystem(named: "Savage Worlds", for: "PZO1E")
        store.setGameSystem(named: "   ", for: "PZO1E")
        await store.waitUntilIdle()

        #expect(store.item(id: "PZO1E")?.classification.gameSystem.label == "Savage Worlds")
        #expect(store.allGameSystems.contains(.named("Savage Worlds")))
        #expect(store.facets.sortedGameSystems.contains(.named("savage worlds")))
        let relaunched = await harness.makeSyncedStore()
        #expect(relaunched.item(id: "PZO1E")?.classification.gameSystem.label == "Savage Worlds")
    }

    @Test func aTypedNameTakesTheSpellingOfTheGameInTheLibrary() async throws {
        let store = await harness.makeSyncedStore()
        let other = try #require(store.items.first { $0.id != "PZO1E" })

        store.setGameSystem(named: "Savage Worlds", for: "PZO1E")
        store.setGameSystem(named: "savage  WORLDS", for: other.id)

        #expect(store.item(id: other.id)?.classification.gameSystem.label == "Savage Worlds")
    }
}
