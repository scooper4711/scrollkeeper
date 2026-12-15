import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts

/// A Paizo store with two customers, each with a token and a library of their own. Like Paizo's, the store session
/// is that of the last customer signed in, whichever session asked.
final class TwoCustomerPaizo: @unchecked Sendable {
    static let first = FakePaizo.account
    static let second = Credentials(email: "player@example.com", password: "second secret")
    /// The library item each customer owns.
    static let firstItemID = "first-1"
    static let secondItemID = "second-1"
    private static let firstPage = Fixtures.libraryPageHTML(
        records: [Fixtures.record(id: firstItemID, name: "First Customer's Book", sku: "PZO1E")], count: 1
    )
    private static let secondPage = Fixtures.libraryPageHTML(
        records: [Fixtures.record(id: secondItemID, name: "Second Customer's Map", sku: "PZO2E", file: "map.pdf")],
        count: 1
    )

    let http: StubHTTPClient
    private let lock = NSLock()
    private var current: String

    /// Answers on `http`, over whatever it answered before, with `first` signed in.
    init(http: StubHTTPClient = StubHTTPClient()) {
        self.http = http
        current = Self.first.email
        install()
    }

    static func token(for email: String) -> String {
        FakePaizo.makeToken(expiresAt: Date().addingTimeInterval(900), label: email)
    }

    private func install() {
        http.on("GET https://store.paizo.com/login.php", text: "<form></form>")
        http.on("https://store.paizo.com/library/", text: "<script>const appUrl = \"https://app.paizo.com\";</script>")
        http.on("POST https://store.paizo.com/login.php?action=check_login") { [self] request in
            let email = signIn(body: String(bytes: request.httpBody ?? Data(), encoding: .utf8) ?? "")
            let landing = email == nil ? "/login.php" : "/account.php"
            return HTTPResponse(data: Data(), finalURL: URL(string: "https://store.paizo.com" + landing))
        }
        http.on("GET https://store.paizo.com/customer/current.jwt") { [self] request in
            HTTPResponse(data: Data(Self.token(for: lock.withLock { current }).utf8), finalURL: request.url)
        }
        http.on("https://app.paizo.com/customer-library") { request in
            let token = FakePaizo.queryValue("token", in: request)
            let html = token == Self.token(for: Self.second.email) ? Self.secondPage : Self.firstPage
            return HTTPResponse(data: Data(html.utf8), finalURL: request.url)
        }
    }

    /// The email of the customer the form names, now signed in, or nil when the password is wrong.
    private func signIn(body: String) -> String? {
        let customer = [Self.first, Self.second].first { body == Self.formBody(for: $0) }
        if let customer {
            lock.withLock { current = customer.email }
        }
        return customer?.email
    }

    /// The body the app's sign-in form sends for `account`.
    private static func formBody(for account: Credentials) -> String {
        let url = URL(string: "https://store.paizo.com/login.php")!
        let fields = [(name: "login_email", value: account.email), (name: "login_pass", value: account.password)]
        return String(bytes: URLRequest.postForm(url, fields: fields).httpBody ?? Data(), encoding: .utf8) ?? ""
    }
}

/// Answers like `inner`, except that a token request, once answered, waits until `open()` before it returns, so a
/// test decides what happens while a token is on its way.
struct GatedTokenHTTPClient: HTTPClient {
    let inner: StubHTTPClient
    private let gate = AsyncStream<Void>.makeStream()

    init(inner: StubHTTPClient) {
        self.inner = inner
    }

    func open() {
        gate.continuation.finish()
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let response = try await inner.send(request)
        if request.url?.path == "/customer/current.jwt" {
            for await _ in gate.stream {}
        }
        return response
    }

    func download(_ request: URLRequest, to destination: URL, progress: @escaping ProgressHandler) async throws {
        try await inner.download(request, to: destination, progress: progress)
    }
}
