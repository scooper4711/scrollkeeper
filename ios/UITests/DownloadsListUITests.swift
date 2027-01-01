import XCTest

/// Drives the iPad app in demo mode, where the library is invented and downloads take seconds.
final class DownloadsListUITests: XCTestCase {
    private let listFooter = "Up to 5 files download at a time; the rest wait."

    override func setUp() {
        continueAfterFailure = false
    }

    /// Long enough that a download is still running whenever a slow simulator gets around to looking.
    private let unhurried = 300

    /// Launches the demo library, whose downloads take eight seconds unless told otherwise.
    @MainActor
    private func launchDemo(downloadSeconds: Int = 8) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo", "-viewMode", "list", "-demoDownloadSeconds", "\(downloadSeconds)"]
        app.launch()
        XCTAssertTrue(app.titleRow("Sample Creature Rulebook").exists, "library did not load")
        return app
    }

    @MainActor
    func testDownloadsListOpensWhenNothingIsDownloading() {
        let app = launchDemo()

        app.buttons["downloads-button"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts[listFooter].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Nothing is downloading."].exists)
    }

    @MainActor
    func testDownloadsListOpensWhileADownloadIsRunning() {
        let app = launchDemo(downloadSeconds: unhurried)
        startDownload(of: "Sample Creature Rulebook", in: app)

        let downloads = app.buttons["downloads-button"].firstMatch
        XCTAssertTrue(downloads.waitForExistence(timeout: 5))
        XCTAssertEqual(downloads.label, "Downloads, 1 in progress")
        downloads.tap()

        XCTAssertTrue(app.staticTexts[listFooter].waitForExistence(timeout: 5), "the downloads list did not open")
        XCTAssertTrue(app.staticTexts["Sample Creature Rulebook PDF"].exists, "the running download is not listed")
        XCTAssertTrue(app.buttons["Cancel All"].isEnabled)
    }

    @MainActor
    func testDownloadsListStaysOpenWhenADownloadFinishes() {
        let app = launchDemo()
        startDownload(of: "Sample Creature Rulebook", in: app)
        app.buttons["downloads-button"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts[listFooter].waitForExistence(timeout: 5))

        // The demo download takes eight seconds; the list must still be there afterwards.
        XCTAssertTrue(app.staticTexts["Nothing is downloading."].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts[listFooter].exists, "the downloads list closed when the download finished")
    }

    @MainActor
    func testRunningDownloadCanBeCanceledFromTheList() {
        let app = launchDemo(downloadSeconds: unhurried)
        startDownload(of: "Sample Creature Rulebook", in: app)
        app.buttons["downloads-button"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Cancel All"].waitForExistence(timeout: 5))

        app.buttons["Cancel All"].tap()

        XCTAssertTrue(app.staticTexts["Nothing is downloading."].waitForExistence(timeout: 5))
    }

    /// Starts a download through the long-press menu of a title in the list.
    @MainActor
    private func startDownload(of title: String, in app: XCUIApplication) {
        app.titleRow(title).press(forDuration: 1.2)
        let download = app.buttons["Download"].firstMatch
        XCTAssertTrue(download.waitForExistence(timeout: 5), "the quick-action menu did not appear")
        download.tap()
    }
}

extension XCUIApplication {
    /// The row of a title in the library list, scrolled into view: the list builds only the rows on screen, and
    /// the demo library has more titles than fit on an iPad. Gives up after `timeout` seconds, which also have to
    /// cover the library loading on a slow simulator. A row behind an iPhone's search field, or close above it, exists
    /// too, but isn't one to press.
    func titleRow(_ title: String, timeout: TimeInterval = 90) -> XCUIElement {
        let row = staticTexts[title]
        let deadline = Date().addingTimeInterval(timeout)
        while !row.waitForExistence(timeout: 1) || isTooNearSearchField(row), Date() < deadline {
            scrollDownWithoutCoasting()
        }
        return row
    }

    /// iOS itself takes no press close above a search field at the bottom of an iPhone. How close differs: less than 30
    /// points above the field's frame on an iPhone 18 Pro, less than 26 on an iPhone SE (3rd generation), both on
    /// iOS 27.2; the suite's ui-tests.md has the measurements. 35 is clear of both, and a caller still asserts what its
    /// press should have done. A press lands on the row's middle. On an iPad the field is at the top, out of the way.
    private func isTooNearSearchField(_ row: XCUIElement) -> Bool {
        let field = searchFields.firstMatch
        guard field.exists, field.frame.midY > frame.midY else { return false }
        return row.frame.midY > field.frame.minY - 35
    }

    /// A title in the cover grid, where VoiceOver reads each cover as one button, with the line below the title (#206).
    func cover(_ title: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }
}

extension XCUIElement {
    /// Moves a list on by a third of its height and holds it there. A swipe lets the list coast, and a list
    /// that coasts past the row has dropped it again by the time the row is looked for.
    func scrollDownWithoutCoasting() {
        let lower = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let upper = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        lower.press(forDuration: 0.1, thenDragTo: upper, withVelocity: .default, thenHoldForDuration: 0.3)
    }
}
