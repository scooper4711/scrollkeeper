import XCTest

/// The small buttons on a title's page and in Downloads (#205): a finger hits them, and VoiceOver has a name for each.
final class SmallButtonsUITests: XCTestCase {
    private let title = "Sample Adventure: The Lighthouse"

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTheTitlePagesButtonsHaveRoomAndNames() {
        let app = launchDemo(downloadSeconds: 1)
        openDetails(in: app)
        XCTAssertTrue(app.buttons["Tags you have used"].exists, "the tag menu has no name")
        assertRoom(app.buttons["Type a Game"], "the pencil")
        assertRoom(app.buttons["Tags you have used"], "the tag menu")

        app.buttons["Type a Game"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.9)).tap()
        XCTAssertTrue(app.buttons["Set"].waitForExistence(timeout: 5), "the pencil's edge doesn't react")
        app.buttons["Cancel"].tap()

        let tag = app.textFields["Add a tag"]
        tag.tap()
        tag.typeText("Lantern\n")
        let remove = app.buttons["Remove the tag Lantern"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "the tag's x has no name")
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5), "the tag is still there")

        app.buttons["Download"].firstMatch.tap()
        let options = app.buttons["Download options"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 20), "the download's menu has no name")
        assertRoom(options, "the download's menu")
        options.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.1)).tap()
        XCTAssertTrue(app.buttons["Delete Download"].waitForExistence(timeout: 5), "the menu's edge doesn't react")
    }

    @MainActor
    func testTheDownloadsListsButtonHasRoomAndAName() {
        let app = launchDemo(downloadSeconds: 300)
        // From the list: on an iPhone a title's details would cover the Downloads button.
        app.titleRow(title).press(forDuration: 1.2)
        let download = app.buttons["Download"].firstMatch
        XCTAssertTrue(download.waitForExistence(timeout: 5), "the title's menu didn't open")
        download.tap()
        app.buttons["downloads-button"].firstMatch.tap()
        let cancel = app.buttons["Cancel this download"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "the row's x has no name")
        assertRoom(cancel, "the row's x")
        cancel.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.1)).tap()
        let empty = app.staticTexts["Nothing is downloading."]
        XCTAssertTrue(empty.waitForExistence(timeout: 10), "its edge doesn't react")
    }

    @MainActor
    private func launchDemo(downloadSeconds: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo", "-viewMode", "list", "-demoDownloadSeconds", "\(downloadSeconds)"]
        app.launch()
        return app
    }

    @MainActor
    private func openDetails(in app: XCUIApplication) {
        let row = app.titleRow(title)
        XCTAssertTrue(row.exists, "the demo title is missing")
        row.tap()
        if !app.buttons["Type a Game"].waitForExistence(timeout: 5) { app.buttons["Details"].tap() }
        XCTAssertTrue(app.buttons["Type a Game"].waitForExistence(timeout: 10), "the details didn't open")
    }

    /// 44 points, less what rounding to the screen's pixels can take.
    @MainActor
    private func assertRoom(_ button: XCUIElement, _ name: String) {
        XCTAssertGreaterThanOrEqual(button.frame.width, 43, "\(name) is \(button.frame.width) points wide")
        XCTAssertGreaterThanOrEqual(button.frame.height, 43, "\(name) is \(button.frame.height) points high")
    }
}
