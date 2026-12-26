import XCTest

/// The Type and Game rows in the details (#159): on an iPad they wrapped mid-word and were drawn over the title.
final class ChoiceRowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTypeAndGameRowsKeepToTheirOwnLines() {
        let app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo", "-viewMode", "list"]
        app.launch()
        let title = "Sample Third-Party Adventure: The Sunken Vault"
        let row = app.titleRow(title)
        XCTAssertTrue(row.exists, "the DriveThruRPG demo title is missing")
        row.tap()
        if !app.buttons["Type"].waitForExistence(timeout: 5) {
            app.buttons["Details"].tap()
        }
        let type = app.buttons["Type"]
        let game = app.buttons["Game"]
        XCTAssertTrue(type.waitForExistence(timeout: 10), "the details pane shows no Type menu")
        XCTAssertTrue(game.exists, "the details pane shows no Game menu")
        attachScreenshot(of: app, named: "Details with Type and Game")

        // The list has the title too: beside the details on an iPad, behind them on an iPhone.
        let heading = app.scrollViews.containing(.button, identifier: "Type").staticTexts[title].firstMatch
        XCTAssertTrue(heading.exists, "the details have no heading")
        XCTAssertLessThanOrEqual(heading.frame.maxY, type.frame.minY, "the Type row is drawn over the title")
        XCTAssertLessThanOrEqual(type.frame.maxY, game.frame.minY, "the Game row is drawn over the Type row")
        XCTAssertLessThan(game.frame.height, type.frame.height * 1.5, "the game's name wrapped onto more lines")
    }

    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
