import XCTest

/// The accounts on iPad and iPhone (#149): the menu's Accounts… opens the shared Accounts sheet, and Sign Out… asks
/// first, then signs out of that account alone.
final class AccountsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The demo's Accounts takes no password (#186): it only offers the way out, to the user's own accounts.
    func testAccountsInTheDemoOnlyOffersToLeaveIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-viewMode", "list"]
        app.launch()
        app.openDemoAccounts()
        let words = "This is the demo library. To use your own accounts, leave the demo first."
        XCTAssertTrue(app.staticTexts[words].exists, "Accounts doesn't say that this is the demo")
        XCTAssertFalse(app.staticTexts["Paizo Library Account"].exists, "the demo's account is on show")
        XCTAssertFalse(app.buttons["Update Password…"].exists, "the demo takes a password")

        // The banner behind the sheet has a Leave Demo too.
        let leave = app.collectionViews.containing(.staticText, identifier: words).buttons["Leave Demo"].firstMatch
        XCTAssertTrue(leave.exists, "Accounts offers no way out")
        leave.tap()

        XCTAssertTrue(app.staticTexts["Paizo Library Account"].waitForExistence(timeout: 30),
                      "leaving the demo didn't show the user's own accounts")
        XCTAssertEqual(app.buttons.matching(identifier: "Sign In…").count, 2, "an account is signed in")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Try the Demo Library"].waitForExistence(timeout: 10), "the demo is still open")
    }

    /// With the demo's accounts kept on show, as the only accounts a test can sign out of.
    func testSigningOutOfTheDemoPaizoLibraryInTheAccountsSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["-viewMode", "list", "-demoAccounts"]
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
    /// Opens the demo library, then the Accounts sheet from the menu that has it.
    func openDemoAccounts() {
        let tryDemo = buttons["Try the Demo Library"]
        XCTAssertTrue(tryDemo.waitForExistence(timeout: 30), "the sign-in screen offers no demo")
        tryDemo.tap()
        XCTAssertTrue(titleRow("Sample Creature Rulebook").exists, "the demo library didn't load")
        openSettingsMenu()
        let accounts = buttons["Accounts…"]
        XCTAssertTrue(accounts.waitForExistence(timeout: 10), "the menu has no Accounts…")
        accounts.tap()
        XCTAssertTrue(navigationBars["Accounts"].waitForExistence(timeout: 10), "Accounts… opened no sheet")
    }

    /// Opens the menu with Accounts… and Settings…: an iPad's Settings button, an iPhone's More.
    func openSettingsMenu() {
        let menu = UIDevice.current.userInterfaceIdiom == .phone ? "More" : "Settings"
        let button = buttons[menu].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "there is no \(menu) menu")
        button.tap()
    }
}
