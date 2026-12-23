import Foundation
@testable import ScrollkeeperKit
import Testing

@Suite struct LibraryQueryTests {
    private let items: [LibraryTitle]

    init() {
        var bounty = Fixtures.entitlement("Pathfinder Bounty #7: Cleanup Duty", sku: "PZOPFB0007E")
        bounty.dateGranted = Date(timeIntervalSince1970: 2)
        let snapshot = CatalogSnapshot(
            entitlements: [
                bounty,
                Fixtures.entitlement("Starfinder Flip-Mat: Cantina PDF", sku: "PZO7300E", file: "map.zip"),
                Fixtures.entitlement("Pathfinder Tales: Nightglass ePub", sku: "PZO8500E", file: "n.epub")
            ],
            metadata: ["PZOPFB0007E": Fixtures.metadata(sku: "PZOPFB0007E", summary: "For 1st- to 4th-level heroes.")],
            tags: ["PZOPFB0007E": ["Played"], "PZO7300E": ["Played", "Table 10"]]
        )
        items = EntitlementGrouper().makeItems(from: snapshot)
    }

    private func titles(
        _ configure: (inout LibraryQuery) -> Void,
        downloaded: Set<String> = [],
        outdated: Set<String> = []
    ) -> [String] {
        var query = LibraryQuery()
        configure(&query)
        let downloads = LibraryDownloads(downloaded: downloaded, outdated: outdated)
        return query.filter(items, downloads: downloads).map(\.sku)
    }

    @Test func scopesSelectPartsOfTheLibrary() {
        #expect(titles { $0.scope = .all }.count == 3)
        #expect(titles({ $0.scope = .downloaded }, downloaded: ["PZO7300E"]) == ["PZO7300E"])
        #expect(titles { $0.scope = .productLine(.maps) } == ["PZO7300E"])
        #expect(titles { $0.scope = .gameSystem(.starfinder1) } == ["PZO7300E"])
        #expect(titles { $0.scope = .tag("Played") } == ["PZOPFB0007E", "PZO7300E"])
    }

    @Test func filtersCombine() {
        #expect(titles { $0.gameSystems = [.pathfinder2] } == ["PZOPFB0007E"])
        #expect(titles { $0.productLines = [.fiction] } == ["PZO8500E"])
        #expect(titles { $0.formats = ["ZIP"] } == ["PZO7300E"])
        #expect(titles { $0.levels = [3] } == ["PZOPFB0007E"])
        #expect(titles { $0.levels = [9] }.isEmpty)
        #expect(titles({ $0.downloadStates = [.downloaded] }, downloaded: ["PZO8500E"]) == ["PZO8500E"])
        #expect(titles({ $0.downloadStates = [.notDownloaded] }, downloaded: ["PZO8500E"])
            == ["PZOPFB0007E", "PZO7300E"])
        #expect(titles({ $0.downloadStates = [.updateAvailable] }, downloaded: ["PZO8500E", "PZO7300E"],
                       outdated: ["PZO7300E"]) == ["PZO7300E"])
        #expect(titles({ $0.downloadStates = [.updateAvailable] }, downloaded: ["PZO8500E"]).isEmpty)
        // The use it is meant for: what in a category is still missing.
        #expect(titles({ $0.scope = .tag("Played"); $0.downloadStates = [.notDownloaded] }, downloaded: ["PZO7300E"])
            == ["PZOPFB0007E"])
        #expect(titles { $0.scope = .tag("Played"); $0.formats = ["PDF"] } == ["PZOPFB0007E"])
    }

    /// #163: any of the values within one filter, and every filter at once.
    @Test func valuesOfOneFilterWidenItAndOtherFiltersNarrowIt() {
        #expect(titles { $0.productLines = [.bounty, .maps] } == ["PZOPFB0007E", "PZO7300E"])
        #expect(titles { $0.gameSystems = [.pathfinder2, .starfinder1] } == ["PZOPFB0007E", "PZO7300E"])
        #expect(titles { $0.formats = ["ZIP", "EPUB"] } == ["PZO7300E", "PZO8500E"])
        #expect(titles { $0.levels = [4, 9] } == ["PZOPFB0007E"])
        #expect(titles { $0.productLines = [.bounty, .maps]; $0.levels = [1, 2, 3] } == ["PZOPFB0007E"])
        #expect(titles { $0.productLines = [.maps, .fiction]; $0.formats = ["PDF"] }.isEmpty)
        #expect(titles({ $0.downloadStates = [.notDownloaded, .updateAvailable] },
                       downloaded: ["PZO7300E", "PZO8500E"], outdated: ["PZO7300E"]) == ["PZOPFB0007E", "PZO7300E"])
    }

    /// The same three forms as Field Guide's filters (tabletop-kit#246).
    @Test func aFiltersRowSaysWhatIsChosen() {
        #expect(LibraryQuery.choiceLabel([]) == "Any")
        #expect(LibraryQuery.choiceLabel(["Maps"]) == "Maps")
        #expect(LibraryQuery.choiceLabel(["Level 1", "Level 2", "Level 3"]) == "3 Chosen")
    }

    @Test func activeFiltersNameEveryChoiceInTheOrderOfThePanel() {
        var query = LibraryQuery()
        #expect(query.activeFilters.isEmpty)
        query.downloadStates = [.updateAvailable, .notDownloaded]
        query.levels = [10, 2, 1]
        query.formats = ["PDF", "EPUB"]
        query.productLines = [.maps, .bounty]
        query.gameSystems = [.starfinder1, .pathfinder2]
        query.sources = [.driveThruRPG, .paizo]
        #expect(query.activeFilters == [
            "Paizo, DriveThruRPG", GameSystem.sorted([.starfinder1, .pathfinder2]).map(\.label).joined(separator: ", "),
            "Bounties, Maps", "EPUB, PDF", "Level 1, 2, 10", "Not Downloaded, Update Available"
        ])
    }

    @Test func searchNeedsEveryWordAndIgnoresCase() {
        #expect(titles { $0.searchText = "CLEANUP bounty" } == ["PZOPFB0007E"])
        #expect(titles { $0.searchText = "table 10" } == ["PZO7300E"])
        #expect(titles { $0.searchText = "pzo8500e" } == ["PZO8500E"])
        #expect(titles { $0.searchText = "cleanup cantina" }.isEmpty)
        #expect(titles { $0.searchText = "   " }.count == 3)
    }

    @Test func knowsWhetherFiltersAreSetAndClearsThem() {
        var query = LibraryQuery()
        #expect(!query.hasFilters)
        query.scope = .downloaded
        query.searchText = "bounty"
        #expect(!query.hasFilters)
        let unfiltered = query
        query.levels = [2]
        query.formats = ["PDF"]
        query.downloadStates = [.notDownloaded]
        query.gameSystems = [.other]
        query.productLines = [.maps]
        #expect(query.hasFilters)
        query.clearFilters()
        #expect(query == unfiltered)
    }

    @Test func downloadFilterLabelsAreDistinct() {
        #expect(Set(DownloadFilter.allCases.map(\.label)).count == 3)
    }

    @Test func facetsCountEveryScope() {
        let facets = LibraryFacets(items: items, downloadedIDs: ["PZO8500E"])
        #expect(facets.count(for: .all) == 3)
        #expect(facets.count(for: .downloaded) == 1)
        #expect(facets.count(for: .productLine(.bounty)) == 1)
        #expect(facets.count(for: .productLine(.rulebook)) == 0)
        #expect(facets.count(for: .gameSystem(.pathfinder2)) == 1)
        #expect(facets.count(for: .gameSystem(.cardGame)) == 0)
        #expect(facets.count(for: .tag("Played")) == 2)
        #expect(facets.count(for: .tag("Unused")) == 0)
        #expect(facets.sortedTags == ["Played", "Table 10"])
        #expect(facets.formats == ["EPUB", "PDF", "ZIP"])
    }

    @Test func titlesSortNaturally() {
        let keys = ["Bounty #10", "Bounty #2", "bounty #1"].map(LibraryTitle.naturalSortKey).sorted()
        #expect(keys == ["bounty #000001", "bounty #000002", "bounty #000010"])
        #expect(LibraryTitle.naturalSortKey("Year 1234567") == "year 1234567")
    }
}

@Suite struct CoverStoreAndSettingsTests {
    @Test func settingsRememberTheDownloadFolder() {
        let storage = InMemorySettingsStorage()
        let settings = SettingsStore(storage: storage)

        #expect(settings.downloadDirectoryPath.isEmpty)
        settings.downloadDirectoryPath = "/Volumes/Books"
        #expect(SettingsStore(storage: storage).downloadDirectoryPath == "/Volumes/Books")
    }

    @Test func clearingASettingRemovesIt() {
        let settings = SettingsStore.inMemory()
        settings.downloadDirectoryBookmark = Data([1, 2, 3])
        settings.downloadDirectoryBookmark = nil
        settings.markFullSyncCompleted(for: .driveThruRPG)
        settings.forgetFullSync(for: .driveThruRPG)

        #expect(settings.downloadDirectoryBookmark == nil)
        #expect(!settings.hasCompletedFullSync(for: .driveThruRPG))
    }

    /// #120: each demo launch made a user-defaults suite, and so a file in `~/Library/Preferences` that stayed.
    @Test func demoSettingsStayInMemoryAndEndWithTheDemo() {
        let demo = LibraryEnvironment.demo()
        demo.settings.downloadDirectoryPath = "/Volumes/Demo Books"

        #expect(demo.settings.downloadDirectoryPath == "/Volumes/Demo Books")
        #expect(LibraryEnvironment.demo().settings.downloadDirectoryPath.isEmpty)
        #expect(UserDefaults.standard.string(forKey: "downloadDirectoryPath") != "/Volumes/Demo Books")
    }

    @Test func liveEnvironmentKeepsDataInApplicationSupport() {
        let environment = LibraryEnvironment.live()
        #expect(environment.dataDirectory.path.hasSuffix("Library/Application Support/Scrollkeeper"))
        #expect(environment.defaultDownloadDirectory.lastPathComponent == "Files")
    }

    @Test func coverFileNamesAreSafe() {
        let covers = CoverStore(directory: URL(filePath: "/tmp/covers"))
        #expect(covers.url(sku: "PZO9500/1E").lastPathComponent == "PZO9500-1E.jpg")
    }
}
