import Foundation
@testable import ScrollkeeperKit
import Testing

/// Recorded sleeps instead of waiting. `@unchecked Sendable`: guarded by `lock`.
final class SleepRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [TimeInterval] = []

    var sleeps: [TimeInterval] { lock.withLock { recorded } }

    var timing: SessionTiming {
        SessionTiming(now: { Date() }, sleep: { [self] seconds in lock.withLock { recorded.append(seconds) } })
    }
}

@Suite struct DriveThruClientTests {
    private let http = StubHTTPClient()
    private let fake: FakeDriveThru
    private let clock = SleepRecorder()
    private let credentials = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))

    init() {
        fake = FakeDriveThru(http: http)
    }

    private func makeClient() -> (DriveThruSession, DriveThruCatalogClient) {
        let session = DriveThruSession(http: http, credentials: credentials, timing: clock.timing)
        return (session, DriveThruCatalogClient(http: http, session: session, timing: clock.timing))
    }

    // MARK: Signing in

    @Test func acceptedKeySignsInAndTheTokenIsReused() async throws {
        fake.installSignIn()
        fake.installLibrary([FakeDriveThru.item(orderProductID: "9001", productID: "579788", name: "Player Core")])
        let (session, client) = makeClient()

        try await session.signIn(with: .applicationKey(FakeDriveThru.key))
        _ = try await client.fetchPage(1)
        _ = try await client.fetchPage(2)

        #expect(http.count(of: "auth_key") == 1)
        let listing = try #require(http.requests.first { $0.url?.path.hasSuffix("order_products") == true })
        #expect(listing.value(forHTTPHeaderField: "Authorization") == FakeDriveThru.validToken())
        #expect(listing.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func rejectedKeySaysSo() async {
        fake.installSignIn()
        let (session, _) = makeClient()

        await #expect(throws: DriveThruError.signInRejected) {
            try await session.signIn(with: .applicationKey("WRONG"))
        }
        #expect(FailureMessage.text(for: DriveThruError.signInRejected)
            == "Signing in failed: DriveThruRPG did not accept the application key.")
    }

    @Test func checkingAWrongKeyLeavesTheTokenInUse() async throws {
        fake.installSignIn()
        fake.installLibrary([FakeDriveThru.item(orderProductID: "9001", productID: "579788", name: "Player Core")])
        let (session, client) = makeClient()
        try await session.signIn(with: .applicationKey(FakeDriveThru.key))

        await #expect(throws: DriveThruError.signInRejected) {
            try await session.check(.applicationKey("WRONG"))
        }
        _ = try await client.fetchPage(1)

        #expect(http.count(of: "auth_key") == 2, "the listing should use the token it had, not ask for another")
    }

    @Test func missingKeyAsksForOne() async {
        try? credentials.delete()
        let (session, _) = makeClient()

        await #expect(throws: DriveThruError.credentialsMissing) { _ = try await session.token() }
    }

    @Test func rejectedTokenIsRenewedOnce() async throws {
        let stale = FakeDriveThru.validToken(label: "stale")
        let fresh = FakeDriveThru.validToken(label: "fresh")
        fake.installSignIn(tokens: [stale, fresh])
        fake.installLibrary([], acceptedTokens: [fresh])
        let (_, client) = makeClient()

        let page = try await client.fetchPage(1)

        #expect(page.items.isEmpty)
        #expect(http.count(of: "auth_key") == 2)
    }

    @Test func expiringTokenIsReplacedBeforeUse() async throws {
        let expiring = FakePaizo.makeToken(expiresAt: Date().addingTimeInterval(60), label: "old")
        let fresh = FakeDriveThru.validToken(label: "fresh")
        fake.installSignIn(tokens: [expiring, fresh])
        let (session, _) = makeClient()

        _ = try await session.token()
        let second = try await session.token()

        #expect(second == fresh)
    }

    // MARK: Listing

    @Test func pageItemsAreReadLeniently() async throws {
        fake.installSignIn()
        let item = FakeDriveThru.item(orderProductID: "9001", productID: "579788", name: "Player Core | PDF",
                                      filters: [("Rule System", "Pathfinder Second Edition Core")])
        let odd: [String: Any] = ["orderProductId": "9002", "productId": 1, "files": "none", "filters": NSNull()]
        // A raw control character, as DriveThruRPG sends now and then.
        let json = Fixtures.jsonString([item, odd, "not an item"])
            .replacingOccurrences(of: "Player Core", with: "Player\u{0B}Core")
        http.on("GET \(FakeDriveThru.api)order_products?", text: json)
        let (_, client) = makeClient()

        let page = try await client.fetchPage(1)

        #expect(page.unreadable == 1)
        #expect(page.items.count == 2)
        let first = try #require(page.items.first)
        #expect(first.name == "Player Core | PDF")
        #expect(first.files.map(\.checksum) == ["0123456789abcdef"])
        #expect(first.filters == [DriveThruFilter(group: "Rule System", name: "Pathfinder Second Edition Core")])
        #expect(first.purchaseDate == DriveThruJSON.date("2026-09-01T12:00:00-05:00"))
        #expect(first.publisherID == "5549")
        #expect(page.items[1].orderProductID == "9002" && page.items[1].files.isEmpty)
    }

    @Test func itemWithoutItsIdentifiersIsUnreadable() async throws {
        fake.installSignIn()
        let twoFilesOneIndex = FakeDriveThru.item(orderProductID: "9001", productID: "2", name: "A", files: [
            .init(index: 0, name: "a.pdf"), .init(index: 0, name: "b.pdf")
        ])
        var noOrder = FakeDriveThru.item(orderProductID: "9002", productID: "3", name: "B")
        noOrder["orderProductId"] = NSNull()
        fake.installLibrary([twoFilesOneIndex, noOrder, FakeDriveThru.item(orderProductID: "9003", productID: "4",
                                                                            name: "C")])
        let (_, client) = makeClient()

        let page = try await client.fetchPage(1)

        #expect(page.items.map(\.orderProductID) == ["9003"])
        #expect(page.unreadable == 2)
    }

    @Test func answerInAnotherFormIsASiteChange() async {
        fake.installSignIn()
        http.on("GET \(FakeDriveThru.api)order_products?", json: ["data": [], "meta": ["currentPage": 1]])
        let (_, client) = makeClient()

        await #expect(throws: DriveThruError.unexpectedResponse(operation: "Loading DriveThruRPG library page 1")) {
            _ = try await client.fetchPage(1)
        }
    }

    @Test func busyStoreIsAskedAgainAfterTheTimeItGives() async throws {
        fake.installSignIn()
        let answers = CallCounter()
        http.on("GET \(FakeDriveThru.api)order_products?") { request in
            answers.next() == 0
                ? HTTPResponse(data: Data(), statusCode: 429, finalURL: request.url, headers: ["Retry-After": "7"])
                : HTTPResponse(data: Data("[]".utf8), finalURL: request.url)
        }
        let (_, client) = makeClient()

        _ = try await client.fetchPage(1)

        #expect(clock.sleeps == [7])
    }

    @Test func storeThatStaysBusyFailsAfterBackingOff() async {
        fake.installSignIn()
        http.on("GET \(FakeDriveThru.api)order_products?", text: "", status: 503)
        let (_, client) = makeClient()

        await #expect(throws: DriveThruError.busy(operation: "Loading DriveThruRPG library page 1")) {
            _ = try await client.fetchPage(1)
        }
        #expect(clock.sleeps == [15, 30])
    }

    @Test func productTakenOffSaleHasNoDetails() async throws {
        fake.installProducts(["579788": FakeDriveThru.product(sku: "PZO12001E", name: "Pathfinder Player Core",
                                                              pageCount: NSNull())])
        let (_, client) = makeClient()

        #expect(try await client.fetchProduct("1") == nil)
        let product = try #require(try await client.fetchProduct("579788"))
        #expect(product.sku == "PZO12001E" && product.pageCount == 0 && product.categories == ["Paizo"])
        #expect(http.count(of: "auth_key") == 0)
    }

    // MARK: Downloads

    @Test func downloadIsPreparedThenChecked() async throws {
        fake.installSignIn()
        fake.installDownload(orderProductID: "9001", preparingChecks: 2)
        let (_, client) = makeClient()

        let url = try await client.downloadURL(for: DriveThruFileLocation(orderProductID: "9001", fileIndex: "3"),
                                               name: "Player Core")

        #expect(url.absoluteString == FakeDriveThru.downloadHost + "9001")
        #expect(http.count(of: "/prepare?siteId=10&index=3&getChecksum=1") == 1)
        #expect(http.count(of: "/check?") == 3)
        #expect(clock.sleeps == [2, 2, 2])
    }

    @Test func downloadThatIsNeverReadyStopsWaiting() async {
        fake.installSignIn()
        fake.installDownload(orderProductID: "9001", preparingChecks: .max)
        let (_, client) = makeClient()

        await #expect(throws: DriveThruError.downloadNotReady(name: "Player Core")) {
            _ = try await client.downloadURL(for: DriveThruFileLocation(orderProductID: "9001", fileIndex: "0"),
                                             name: "Player Core")
        }
        #expect(clock.sleeps.count == DriveThruCatalogClient.preparePollLimit)
    }

    @Test func fileLocationsRoundTripThroughThePath() {
        let location = DriveThruFileLocation(orderProductID: "9001", fileIndex: "2")
        #expect(DriveThruFileLocation(path: location.path) == location)
        #expect(DriveThruFileLocation(path: "https://bucket.example/book.pdf") == nil)
        #expect(DriveThruFileLocation(path: "order_products//files/2") == nil)
    }

    @Test func everyErrorSaysWhatFailed() {
        let errors: [DriveThruError] = [
            .credentialsMissing, .http(operation: "Loading", status: 500), .http(operation: "Loading", status: 404),
            .unexpectedResponse(operation: "Loading"), .busy(operation: "Loading"),
            .downloadNotReady(name: "Book"), .fileUnavailable(name: "Book")
        ]
        for error in errors {
            #expect(FailureMessage.text(for: error).contains("DriveThruRPG"))
        }
    }
}
