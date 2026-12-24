import XCTest

/// On an iPhone the bar has the filters, the downloads and a menu with the rest; a title opens its details.
final class PhoneLayoutUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "Only an iPhone has the narrow bar.")
        continueAfterFailure = false
    }

    /// Launched without a view mode, since a launch argument would outrank the one the menu saves.
    @MainActor
    func testTheMenuSwitchesBetweenTheCoversAndTheList() {
        launchDemo(viewMode: nil)

        choose("Covers")
        let row = app.cells.firstMatch
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "the covers are not a list")
        choose("List")
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testTheColumnsShowAsTheList() {
        launchDemo(viewMode: "columns")
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testChoosingATitleOpensItsDetails() {
        launchDemo(viewMode: "covers")
        app.cover("Sample Adventure: The Lighthouse").tap()
        XCTAssertTrue(app.links["View on paizo.com"].waitForExistence(timeout: 5), app.debugDescription)
    }

    /// The filters are a sheet here (#163): it stays open between choices, and Done closes it.
    @MainActor
    func testTheFiltersAreASheetThatStaysOpen() {
        launchDemo(viewMode: "list")

        app.buttons["filter-button"].firstMatch.tap()
        app.chooseFilters(["Level 1", "Level 2", "Level 3"], in: "Level")
        app.keepScreenshot(named: "phone filters open")
        app.buttons["Done"].tap()

        XCTAssertTrue(app.collectionViews["filter-panel"].waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(app.staticTexts["active-filters"].label, "Level 1, 2, 3")
        app.keepScreenshot(named: "phone filters closed")

        app.buttons["filter-button"].firstMatch.tap()
        app.buttons["filter-panel-clear"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["active-filters"].waitForNonExistence(timeout: 5), app.debugDescription)
    }

    /// A large iPhone on its side is wide enough for more columns, but the filters are still a sheet with Done.
    @MainActor
    func testTheFiltersAreASheetInLandscapeToo() {
        launchDemo(viewMode: "list")
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }

        app.buttons["filter-button"].firstMatch.tap()
        app.chooseFilters(["Level 1", "Level 2"], in: "Level")
        app.keepScreenshot(named: "phone landscape filters open")
        XCTAssertTrue(app.buttons["filter-panel-clear"].isHittable, "Clear Filters is out of reach")
        app.buttons["Done"].tap()

        XCTAssertTrue(app.collectionViews["filter-panel"].waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(app.staticTexts["active-filters"].label, "Level 1, 2")
    }

    /// Back from the library shows the sidebar and stays there, rather than bouncing back to All Titles.
    @MainActor
    func testBackFromTheLibraryStaysOnTheSidebar() {
        launchDemo(viewMode: "covers")

        goBackToTheSidebar(from: "All Titles")
        app.staticTexts["Rulebooks"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Rulebooks"].waitForExistence(timeout: 5), app.debugDescription)
        goBackToTheSidebar(from: "Rulebooks")
    }

    @MainActor
    private func goBackToTheSidebar(from scope: String) {
        let library = app.navigationBars[scope]
        library.buttons["Back"].tap()
        XCTAssertTrue(library.waitForNonExistence(timeout: 5), app.debugDescription)
        // The bounce came a moment after the sidebar appeared, so check that the library does not come back.
        XCTAssertFalse(app.navigationBars["All Titles"].waitForExistence(timeout: 3),
                       "went back to the library: \(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["Downloaded"].firstMatch.isHittable, app.debugDescription)
    }

    @MainActor
    private func launchDemo(viewMode: String?) {
        app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo"] + (viewMode.map { ["-viewMode", $0] } ?? [])
        app.launch()
        // One of the account's first titles: a list has no rows yet for those below the edge of a small screen.
        // The list has it as a text, the covers as a button.
        let title = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Sample Adventure Path #1'"))
        XCTAssertTrue(title.firstMatch.waitForExistence(timeout: 30), "library did not load")
    }

    @MainActor
    private func choose(_ viewMode: String) {
        app.buttons["More"].firstMatch.tap()
        let item = app.buttons[viewMode].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        item.tap()
    }
}
