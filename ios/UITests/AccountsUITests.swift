import XCTest

/// The accounts on iPad (#149): the Settings menu's Accounts… opens the shared Accounts sheet, and Sign Out… asks
/// first, then signs out of that account alone.
final class AccountsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSigningOutOfTheDemoPaizoLibraryInTheAccountsSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["-viewMode", "list"]
        app.launch()
        app.openDemoAccounts()
        XCTAssertTrue(app.staticTexts["Paizo Library Account"].exists, "the sheet has no Paizo Library account")
        XCTAssertTrue(app.staticTexts["DriveThruRPG Account"].exists, "the sheet has no DriveThruRPG account")

        app.buttons.matching(identifier: "Sign Out…").firstMatch.tap()
        let confirm = app.buttons["Sign Out"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "Sign Out… didn't ask first")
        confirm.tap()

        XCTAssertTrue(app.staticTexts["Not signed in"].waitForExistence(timeout: 30), "the account stayed signed in")
        XCTAssertTrue(app.buttons["Sign In…"].exists, "a signed-out account offers no Sign In…")
        XCTAssertEqual(app.buttons.matching(identifier: "Sign Out…").count, 1,
                       "signing out of Paizo signed out of DriveThruRPG too")
        app.buttons["Done"].tap()
        XCTAssertFalse(app.staticTexts["Paizo Library Account"].waitForExistence(timeout: 2), "Done left the sheet up")
    }
}

extension XCUIApplication {
    /// Opens the demo library, then the Accounts sheet from the Settings menu.
    func openDemoAccounts() {
        let tryDemo = buttons["Try the Demo Library"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 30), "the sign-in screen offers no demo")
        tryDemo.tap()
        XCTAssertTrue(titleRow("Sample Creature Rulebook").exists, "the demo library didn't load")
        buttons["Settings"].tap()
        let accounts = buttons["Accounts…"]
        XCTAssertTrue(accounts.waitForExistence(timeout: 10), "the Settings menu has no Accounts…")
        accounts.tap()
        XCTAssertTrue(navigationBars["Accounts"].waitForExistence(timeout: 10), "Accounts… opened no sheet")
    }
}
