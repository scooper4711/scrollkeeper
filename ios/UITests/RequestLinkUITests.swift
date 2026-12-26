import XCTest

/// The `scrollkeeper` links another toolkit app opens to bring Scrollkeeper forward, or to have it download a
/// title (app-handoff 2.9).
final class RequestLinkUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheLinkBringsTheAppForwardInTheWindowItHas() throws {
        let app = launchDemo()
        let scope = app.staticTexts["Downloaded"].firstMatch
        // An iPhone starts in the library, with the sidebar behind Back.
        if !scope.exists { app.navigationBars["All Titles"].buttons["Back"].tap() }
        XCTAssertTrue(scope.waitForExistence(timeout: 10), "the sidebar didn't appear")
        scope.tap()
        let library = app.navigationBars["Downloaded"]
        XCTAssertTrue(library.waitForExistence(timeout: 5), app.debugDescription)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "the app didn't leave the foreground")

        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "scrollkeeper://")))

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the link didn't bring the app forward")
        // A window opened for the link would show All Titles, as a new one does.
        XCTAssertTrue(library.waitForExistence(timeout: 10), "the link opened a window of its own")
    }

    func testADownloadRequestShowsTheTitleAndDownloadsIt() throws {
        let app = launchDemo(downloadSeconds: 300)

        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "scrollkeeper://download?sku=DEMO1003E&app=mapsmith")))

        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        if isPhone {
            // The title's details, a sheet over the Downloads button.
            XCTAssertTrue(app.staticTexts["DEMO1003E"].waitForExistence(timeout: 30), "the title isn't shown")
            app.swipeDown(velocity: .fast)
        }
        let downloads = app.buttons["downloads-button"].firstMatch
        let isDownloading = NSPredicate(format: "label == %@", "Downloads, 1 in progress")
        let started = expectation(for: isDownloading, evaluatedWith: downloads)
        wait(for: [started], timeout: 30)
        if isPhone { return }
        let cover = app.cover("Sample Creature Rulebook")
        XCTAssertTrue(cover.waitForExistence(timeout: 5), "the title isn't shown")
        XCTAssertTrue(cover.isSelected, "the title isn't selected")
    }

    func testARequestFromAnUnknownAppIsRefused() throws {
        let app = launchDemo()

        XCUIDevice.shared.system.open(try XCTUnwrap(URL(string: "scrollkeeper://download?sku=DEMO1003E&app=other")))

        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10), "no alert said why")
        XCTAssertEqual(app.buttons["downloads-button"].firstMatch.label, "Downloads")
    }

    private func launchDemo(downloadSeconds: Int = 8) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo", "-viewMode", "covers", "-demoDownloadSeconds", "\(downloadSeconds)"]
        app.launch()
        let title = app.cover("Field Guide Sample Monster Core")
        XCTAssertTrue(title.waitForExistence(timeout: 30), "the library didn't load")
        return app
    }
}
