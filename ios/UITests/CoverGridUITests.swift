import XCTest

/// What VoiceOver is told about a cover (#206): one button with the title, its state, and the menu's actions.
final class CoverGridUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testACoverIsOneButtonThatSaysWhatItIs() {
        let app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo", "-viewMode", "covers", "-demoDownloadSeconds", "1"]
        app.launch()
        let title = "Sample Adventure: The Lighthouse"
        let cover = app.cover(title)
        XCTAssertTrue(cover.waitForExistence(timeout: 90), "the cover isn't a button")
        XCTAssertTrue(cover.label.hasSuffix("Adventures"), "the line below the title is missing: \(cover.label)")
        XCTAssertFalse(cover.isSelected, "selected before anyone chose it")
        XCTAssertEqual(cover.value as? String ?? "", "", "a badge before any download")

        cover.press(forDuration: 1.2)
        let download = app.buttons["Download"].firstMatch
        XCTAssertTrue(download.waitForExistence(timeout: 5), "the cover's menu didn't open")
        download.tap()
        let isDownloaded = expectation(for: NSPredicate(format: "value == 'Downloaded'"), evaluatedWith: cover)
        wait(for: [isDownloaded], timeout: 20)

        cover.tap()
        let isSelected = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: cover)
        wait(for: [isSelected], timeout: 30)
    }
}
