@testable import ScrollkeeperKit
import Testing

/// The same addresses as in Scrollkeeper for Android's `PaizoAddressTest`.
@Suite struct PaizoEndpointsTests {
    private let known = PaizoEndpoints.standard

    @Test(arguments: ["https://paizo.com", "https://app.paizo.com", "https://Library.Paizo.com/path"])
    func takesAnAddressOfPaizos(address: String) {
        #expect(known.applying(libraryPageHTML: page(address)).app.absoluteString == address)
    }

    @Test(arguments: [
        "https://library.example", "https://paizo.com.example", "https://notpaizo.com", "https://example/paizo.com",
        "https://app.paizo.com@library.example", "https://library.example#.paizo.com", "https://user@app.paizo.com",
        "https://app.paizo.com:8443", "https://library.example?.paizo.com", #"https://library.example\.paizo.com"#,
        "https://", "http://app.paizo.com"
    ])
    func keepsTheKnownAddressForAnyOther(address: String) {
        let applied = known.applying(libraryPageHTML: page(address))
        #expect(applied.app == known.app)
        #expect(applied.appID == "id1")
    }

    private func page(_ address: String) -> String {
        #"<script>const appUrl = "\#(address)"; const appId = "id1";</script>"#
    }
}
