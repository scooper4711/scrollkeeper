import XCTest

/// Turns the device upright before each test, so a simulator that an earlier job left on its side doesn't put half a
/// page below the edge. The test bundle's principal class (`NSPrincipalClass`): XCTest makes one before the first
/// test, so no test has to ask for it. A test that needs the device on its side turns it after this.
@objc(UprightDevice)
final class UprightDevice: NSObject, XCTestObservation {
    override init() {
        super.init()
        XCTestObservationCenter.shared.addTestObserver(self)
    }

    func testCaseWillStart(_ testCase: XCTestCase) {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }
}
