import AppNotices
@testable import ScrollkeeperUI
import Testing

/// What About must hold: Paizo's policy asks for a way to reach the author, and ZIPFoundation's license for its notice.
@Suite("About")
struct AboutTests {
    @Test("The Mac's panel names the contact, the privacy policy and ZIPFoundation's license")
    func panelText() {
        let text = AboutInfo.scrollkeeper.panelText
        #expect(text.contains("Contact: https://github.com/scooper4711/scrollkeeper/issues"))
        #expect(text.contains("https://github.com/scooper4711/scrollkeeper/blob/main/PRIVACY.md"))
        #expect(text.contains("Copyright (c) 2017-2025 Thomas Zoechling"))
        #expect(text.contains("Scrollkeeper uses trademarks and/or copyrights owned by Paizo Inc."))
    }
}
