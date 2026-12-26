import XCTest

/// About in Settings on iPad and iPhone (#204): which version this is, and the links Paizo's policy and the App Store
/// ask for.
final class AboutUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAboutShowsTheVersionAndTheLinks() {
        let app = XCUIApplication()
        app.launch()
        let downloads = app.buttons["downloads-button"].firstMatch
        XCTAssertTrue(downloads.waitForExistence(timeout: 30), "the library didn't open")
        app.openSettingsMenu()
        let open = app.buttons["Settings…"]
        XCTAssertTrue(open.waitForExistence(timeout: 10), "the Settings menu has no Settings…")
        open.tap()
        let about = app.buttons["About Scrollkeeper"]
        XCTAssertTrue(about.waitForExistence(timeout: 10), "Settings has no About Scrollkeeper")
        about.tap()

        let version = app.staticTexts["aboutVersion"]
        XCTAssertTrue(version.waitForExistence(timeout: 10), "About shows no version")
        XCTAssertTrue(version.label.hasPrefix("Version "), "the version reads \(version.label)")
        for link in ["Contact the Author", "Privacy Policy"] {
            for _ in 0..<5 where !app.buttons[link].exists && !app.links[link].exists { app.swipeUp() }
            XCTAssertTrue(app.buttons[link].exists || app.links[link].exists, "About has no link \(link)")
        }
    }
}
