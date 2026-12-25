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
    /// How many cookies the app had removed when `current` signed in: more since then means nobody is signed in.
    private var removalsAtSignIn = 0

    /// Answers on `http`, over whatever it answered before, with `first` signed in.
    init(http: StubHTTPClient = StubHTTPClient()) {
        self.http = http
        current = Self.first.email
        install()
    }

    /// One time for the whole run, so that asking twice gives the same token.
    private static let tokenExpiry = Date().addingTimeInterval(900)

    static func token(for email: String) -> String {
        FakePaizo.makeToken(expiresAt: tokenExpiry, label: email)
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
            let removals = http.removedCookies.count
            let customer = lock.withLock { removals == removalsAtSignIn ? current : nil }
            return HTTPResponse(data: Data((customer.map(Self.token) ?? "").utf8), finalURL: request.url)
        }
        http.on("https://app.paizo.com/customer-library") { request in
            let token = FakePaizo.queryValue("token", in: request)
            let html = token == Self.token(for: Self.second.email) ? Self.secondPage : Self.firstPage
            return HTTPResponse(data: Data(html.utf8), finalURL: request.url)
        }
    }

    /// The email of the customer the form names, now signed in, or nil when the password is wrong. Like Paizo's, the
    /// email is matched whatever its case and the spaces around it.
    private func signIn(body: String) -> String? {
        let fields = Self.fields(of: body)
        let email = fields["login_email"]?.trimmingCharacters(in: .whitespaces).lowercased()
        let customer = [Self.first, Self.second].first { $0.email == email && $0.password == fields["login_pass"] }
        if let customer {
            let removals = http.removedCookies.count
            lock.withLock {
                current = customer.email
                removalsAtSignIn = removals
            }
        }
        return customer?.email
    }

    /// The fields of a form-encoded body.
    private static func fields(of body: String) -> [String: String] {
        var components = URLComponents()
        components.percentEncodedQuery = body
        let pairs = (components.queryItems ?? []).map { ($0.name, $0.value ?? "") }
        return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
    }
}

/// Answers like `inner`, except that a token request, once answered, waits until `open()` (or until its task is
/// canceled, which ends the gate) before it returns, so a test decides what happens while a token is on its way.
/// When `throwsWhenCanceled`, a canceled request throws, as URLSession's do, instead of returning its answer.
struct GatedTokenHTTPClient: HTTPClient {
    let inner: StubHTTPClient
    let throwsWhenCanceled: Bool
    private let gate = AsyncStream<Void>.makeStream()

    init(inner: StubHTTPClient, throwsWhenCanceled: Bool = false) {
        self.inner = inner
        self.throwsWhenCanceled = throwsWhenCanceled
    }

    func open() {
        gate.continuation.finish()
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let response = try await inner.send(request)
        if request.url?.path == "/customer/current.jwt" {
            for await _ in gate.stream {}
            if throwsWhenCanceled {
                try Task.checkCancellation()
            }
        }
        return response
    }

    func download(_ request: URLRequest, to destination: URL, progress: @escaping ProgressHandler) async throws {
        try await inner.download(request, to: destination, progress: progress)
    }
}
