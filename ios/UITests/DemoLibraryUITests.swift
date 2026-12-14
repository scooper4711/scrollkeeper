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

        app.buttons["Filter"].tap()
        let driveThru = app.buttons["DriveThruRPG"]
        XCTAssertTrue(driveThru.waitForExistence(timeout: 10), "the filter menu has no Store choice")
        driveThru.tap()

        XCTAssertTrue(app.titleRow("Sample Third-Party Adventure: The Sunken Vault").exists,
                      "the DriveThruRPG title is missing")
        XCTAssertTrue(app.staticTexts["Sample Player Rulebook"].exists, "the title from both stores is missing")
        XCTAssertFalse(app.staticTexts["Field Guide Sample Monster Core"].exists, "the Store filter kept a Paizo title")
    }
}
