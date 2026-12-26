import XCTest

/// The demo library from the sign-in screen, as App Review reaches it (#44): no launch argument, no account.
final class DemoLibraryUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheDemoLibraryOpensFromTheSignInScreenAndCanBeLeft() {
        let app = XCUIApplication()
        app.launchArguments = ["-viewMode", "list"]
        app.launch()
        let tryDemo = app.buttons["Try the Demo Library"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 30), "the sign-in screen offers no demo")

        tryDemo.tap()

        // The toolkit's titles come first in the list; the rulebook is further down.
        XCTAssertTrue(app.titleRow("Field Guide Sample Monster Core").exists, "the toolkit's demo titles are missing")
        XCTAssertTrue(app.titleRow("Sample Creature Rulebook").exists, "the demo library didn't load")
        app.buttons["Leave Demo"].tap()
        XCTAssertTrue(app.buttons["Try the Demo Library"].waitForExistence(timeout: 30),
                      "leaving the demo didn't return to signing in")
    }

    /// A pane left open at the last launch stays closed on an iPad (#89): it would cover the demo button.
    func testDetailsLeftOpenDoNotCoverTheDemoButtonAtLaunch() {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-viewMode", "list", "-showInspector", "YES"]
        app.launch()
        let tryDemo = app.buttons["Try the Demo Library"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 30), "the sign-in screen offers no demo")
        XCTAssertFalse(app.staticTexts["No Title Selected"].exists, "the details opened empty at launch")

        tryDemo.tap()

        XCTAssertTrue(app.titleRow("Sample Creature Rulebook").exists, "the first tap didn't open the demo")
    }

    /// The demo is signed in to DriveThruRPG too (#61): its titles show, and the Store filter keeps only them.
    func testTheStoreFilterKeepsTheDriveThruRPGTitles() {
        let app = XCUIApplication()
        app.launchArguments = ["-viewMode", "list"]
        app.launch()
        let tryDemo = app.buttons["Try the Demo Library"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 30), "the sign-in screen offers no demo")
        tryDemo.tap()
        XCTAssertTrue(app.titleRow("Field Guide Sample Monster Core").exists, "the demo library didn't load")

        app.buttons["filter-button"].firstMatch.tap()
        app.chooseFilters(["DriveThruRPG"], in: "Store")
        app.closeFilters()

        XCTAssertTrue(app.titleRow("Sample Third-Party Adventure: The Sunken Vault").exists,
                      "the DriveThruRPG title is missing")
        XCTAssertTrue(app.staticTexts["Sample Player Rulebook"].exists, "the title from both stores is missing")
        XCTAssertFalse(app.staticTexts["Field Guide Sample Monster Core"].exists, "the Store filter kept a Paizo title")
    }

    func testSeveralChoicesInOneOpeningOfTheFiltersInPortrait() {
        chooseThreeLevelsAndATypeInOneOpening(.portrait)
    }

    func testSeveralChoicesInOneOpeningOfTheFiltersInLandscape() {
        chooseThreeLevelsAndATypeInOneOpening(.landscapeLeft)
    }

    /// Three levels show the titles for any of them, and a type narrows those (#163). The panel stays open throughout.
    private func chooseThreeLevelsAndATypeInOneOpening(_ orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo", "-viewMode", "list"]
        app.launch()
        XCTAssertTrue(app.titleRow("Field Guide Sample Monster Core").exists, "the demo library didn't load")
        XCTAssertEqual(app.buttons["filter-button"].firstMatch.label, "Filter")

        app.buttons["filter-button"].firstMatch.tap()
        app.chooseFilters(["Level 1", "Level 2", "Level 3"], in: "Level")
        app.keepScreenshot(named: "filters open")
        XCTAssertTrue(app.buttons["filter-panel-clear"].isHittable, "Clear Filters is out of reach")
        app.chooseFilters(["Bounties"], in: "Type")
        app.closeFilters()

        XCTAssertEqual(app.buttons["filter-button"].firstMatch.label, "Filter, 2 on")
        XCTAssertEqual(app.staticTexts["active-filters"].label, "Bounties · Level 1, 2, 3")
        XCTAssertTrue(app.staticTexts["Sample Bounty #1: The Missing Cat"].exists, "the bounty for level 1 is missing")
        XCTAssertFalse(app.staticTexts["Field Guide Sample Monster Core"].exists, "a title without a level stayed")
        app.keepScreenshot(named: "filters closed")

        app.buttons["active-filters-clear"].tap()

        XCTAssertTrue(app.titleRow("Field Guide Sample Monster Core").exists, "Clear Filters left titles out")
        XCTAssertFalse(app.staticTexts["active-filters"].exists, "the line stayed with no filter on")
        XCTAssertEqual(app.buttons["filter-button"].firstMatch.label, "Filter")
    }
}

extension XCUIApplication {
    /// Opens one filter in the open panel and checks each value, which must leave the panel open and be selected.
    func chooseFilters(_ values: [String], in filter: String) {
        let panel = collectionViews["filter-panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "the filters didn't open")
        openFilterSheetFully()
        let row = panel.buttons[filter]
        bringIntoTheClear(row, in: panel)
        row.tap()
        for value in values {
            let choice = panel.buttons[value]
            bringIntoTheClear(choice, in: panel)
            choice.tap()
            let selected = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: choice)
            XCTAssertEqual(XCTWaiter().wait(for: [selected], timeout: 5), .completed, "\(value) isn't selected")
        }
        XCTAssertTrue(panel.exists, "the filters closed after a choice")
        scrollFiltersToTheTop(panel)
    }

    /// An upright iPhone opens the filters at half its height, where a drag in the list moves the sheet instead.
    private func openFilterSheetFully() {
        let bar = navigationBars["Filters"]
        guard bar.exists, bar.frame.minY > frame.height * 0.3 else { return }
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
    }

    /// Scrolls down to a row until it is above Clear Filters. Behind it, a row counts as hittable, but a tap misses it.
    private func bringIntoTheClear(_ row: XCUIElement, in panel: XCUIElement) {
        // A filter just opened takes a moment to show its values.
        _ = row.waitForExistence(timeout: 1)
        for _ in 0..<20 {
            if row.exists, row.frame.maxY <= buttons["filter-panel-clear"].frame.minY { return }
            panel.scrollDownWithoutCoasting()
        }
    }

    /// Where the next filter is looked for. Game is the first row every library has; behind an iPhone's title bar it
    /// counts as hittable too.
    private func scrollFiltersToTheTop(_ panel: XCUIElement) {
        let first = panel.buttons["Game"]
        let bar = navigationBars["Filters"]
        for _ in 0..<8 {
            if first.exists, first.frame.minY >= (bar.exists ? bar.frame.maxY : panel.frame.minY) { return }
            panel.swipeDown(velocity: .slow)
        }
    }

    /// Closes the filters: with Done in an iPhone's sheet, with a tap beside the panel on an iPad.
    func closeFilters() {
        let done = buttons["Done"].firstMatch
        if done.exists { done.tap() } else { coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.95)).tap() }
        XCTAssertTrue(collectionViews["filter-panel"].waitForNonExistence(timeout: 10), "the filters stayed open")
    }

    func keepScreenshot(named name: String) {
        let picture = XCTAttachment(screenshot: screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        XCTContext.runActivity(named: name) { $0.add(picture) }
    }

    private func expectation(for predicate: NSPredicate, evaluatedWith element: XCUIElement) -> XCTestExpectation {
        XCTNSPredicateExpectation(predicate: predicate, object: element)
    }
}
