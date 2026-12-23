import ScrollkeeperKit
@testable import ScrollkeeperUI
import Testing

@Suite struct FilterLabelTests {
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
}
