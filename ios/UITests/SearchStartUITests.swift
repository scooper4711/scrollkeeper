import XCTest

/// A search made at the end of the library opened near the end of what it found (#235).
final class SearchStartUITests: XCTestCase {
    private let firstFound = "Field Guide Sample Alien Core"
    private let lastFound = "Sample Third-Party Adventure: The Sunken Vault"

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testASearchStartsAtItsFirstTitleInTheList() throws {
        try searchFromTheEnd(of: "list")
    }

    @MainActor
    func testASearchStartsAtItsFirstTitleInTheCovers() throws {
        try searchFromTheEnd(of: "covers")
    }

    @MainActor
    func testASearchStartsAtItsFirstTitleInTheColumns() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .phone, "an iPhone has no columns")
        try searchFromTheEnd(of: "columns")
    }

    @MainActor
    private func searchFromTheEnd(of viewMode: String) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ScrollkeeperDemo", "-viewMode", viewMode]
        app.launch()
        XCTAssertTrue(try app.comesToShow(firstFound, within: 90), "library did not load")
        var screen = try app.readScreen()
        for _ in 0..<20 {
            if screen.shows(lastFound) { break }
            app.swipeUp()
            screen = try app.readScreen()
        }
        XCTAssertTrue(screen.shows(lastFound), "the end of the library wasn't reached")
        XCTAssertFalse(screen.shows(firstFound), "the library fits on the screen")

        // On an iPad the field is behind a button.
        let field = app.searchFields.firstMatch
        if !field.exists { app.buttons["Search"].firstMatch.tap() }
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("sample")

        XCTAssertTrue(try app.comesToShow(firstFound, within: 30), "the search doesn't start at its first title")
        XCTAssertFalse(try app.readScreen().shows(lastFound), "what was found fits on the screen, which proves nothing")
    }
}

private extension XCUIApplication {
    /// Everything on the screen in one reading. Asking for each element by itself took 20 seconds on a busy Mac.
    func readScreen() throws -> Screen {
        Screen(root: try snapshot())
    }

    func comesToShow(_ title: String, within seconds: TimeInterval) throws -> Bool {
        let end = Date.now.addingTimeInterval(seconds)
        repeat {
            if try readScreen().shows(title) { return true }
            Thread.sleep(forTimeInterval: 0.5)
        } while Date.now < end
        return false
    }
}

@MainActor
private struct Screen {
    private let root: any XCUIElementSnapshot
    private let elements: [any XCUIElementSnapshot]

    init(root: any XCUIElementSnapshot) {
        self.root = root
        elements = Self.all(in: root)
    }

    /// Whether the whole title is between the demo's banner and the keyboard or the screen's lower edge. The list and
    /// the covers also hold some titles behind those. The list has a title as a text, the covers as a button that also
    /// says the line below it.
    func shows(_ title: String) -> Bool {
        guard let banner = elements.first(where: { $0.elementType == .button && $0.label == "Leave Demo" }) else {
            return false
        }
        let keyboard = elements.first { $0.elementType == .keyboard }
        let lowerEdge = keyboard?.frame.minY ?? root.frame.maxY
        return elements.contains {
            [.staticText, .button].contains($0.elementType) && $0.label.hasPrefix(title)
                && $0.frame.minY >= banner.frame.midY && $0.frame.maxY <= lowerEdge
        }
    }

    private static func all(in element: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
        [element] + element.children.flatMap { all(in: $0) }
    }
}
