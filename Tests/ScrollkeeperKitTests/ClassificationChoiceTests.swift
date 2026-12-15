import Foundation
@testable import ScrollkeeperKit
import Testing

@Suite struct ClassificationChoiceGroupingTests {
    private let grouper = EntitlementGrouper()

    @Test func aChoiceWinsOverTheClassifierAndKeepsTheAutomaticValues() {
        let entitlement = Fixtures.entitlement("Pathfinder Bounty #7: Cleanup Duty", sku: "PZOPFB0007E")
        let automatic = grouper.makeItems(from: CatalogSnapshot(entitlements: [entitlement]))[0]
        let choice = ClassificationChoice(gameSystem: .other, productLine: .maps)

        let item = grouper.makeItems(
            from: CatalogSnapshot(entitlements: [entitlement], choices: ["PZOPFB0007E": choice]),
            reusing: [automatic]
        )[0]

        #expect(item.classification.gameSystem == .other)
        #expect(item.classification.productLine == .maps)
        #expect(item.classification.number == automatic.classification.number)
        #expect(item.automaticClassification == automatic.classification)
        #expect(item.choice == choice)
        #expect(item.searchText.contains("maps"))
    }

    @Test func aChoiceOfOnlyTheTypeKeepsTheAutomaticGame() {
        let entitlement = Fixtures.entitlement("Pathfinder Bounty #7: Cleanup Duty", sku: "PZOPFB0007E")
        let snapshot = CatalogSnapshot(
            entitlements: [entitlement], choices: ["PZOPFB0007E": ClassificationChoice(productLine: .other)]
        )
        let item = grouper.makeItems(from: snapshot)[0]

        #expect(item.classification.productLine == .other)
        #expect(item.classification.gameSystem == item.automaticClassification.gameSystem)
    }
}

@MainActor
@Suite struct ClassificationChoiceStoreTests {
    private let harness = StoreHarness()

    @Test func chosenTypeAndGameAreStoredAndSurviveARelaunch() async throws {
        let store = await harness.makeSyncedStore()
        let otherLine = ProductLine.gameAids

        store.setProductLine(otherLine, for: "PZO1E")
        store.setGameSystem(.starfinder2, for: "PZO1E")
        store.setGameSystem(.other, for: "unknown")
        await store.waitUntilIdle()

        let item = try #require(store.item(id: "PZO1E"))
        #expect(item.classification.productLine == otherLine)
        #expect(item.classification.gameSystem == .starfinder2)
        #expect(store.facets.count(for: .gameSystem(.starfinder2)) == 1)
        let relaunched = await harness.makeSyncedStore()
        #expect(relaunched.item(id: "PZO1E")?.choice == ClassificationChoice(gameSystem: .starfinder2,
                                                                           productLine: otherLine))
    }

    @Test func choosingTheAutomaticValueAgainForgetsTheChoice() async throws {
        let store = await harness.makeSyncedStore()
        let automatic = try #require(store.item(id: "PZO1E")).automaticClassification

        store.setGameSystem(.starfinder2, for: "PZO1E")
        store.setGameSystem(automatic.gameSystem, for: "PZO1E")
        await store.waitUntilIdle()

        #expect(store.item(id: "PZO1E")?.choice.isEmpty == true)
        #expect(store.snapshot.choices.isEmpty)
        #expect(await harness.makeSyncedStore().item(id: "PZO1E")?.choice.isEmpty == true)
    }

    @Test func choicesStayWhenTheAccountIsRemoved() async throws {
        let store = await harness.makeSyncedStore()
        store.setGameSystem(.starfinder2, for: "PZO1E")

        try await store.signOut()
        await store.waitUntilIdle()

        #expect(store.snapshot.choices["PZO1E"]?.gameSystem == .starfinder2)
        #expect(await store.repository.load().choices["PZO1E"]?.gameSystem == .starfinder2)
    }
}
