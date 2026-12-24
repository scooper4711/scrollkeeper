import Foundation
import TablesideAccounts

/// The session's view of time. Tests substitute a clock they control.
public struct SessionTiming: Sendable {
    public var now: @Sendable () -> Date
    public var sleep: @Sendable (TimeInterval) async -> Void

    public init(now: @escaping @Sendable () -> Date, sleep: @escaping @Sendable (TimeInterval) async -> Void) {
        self.now = now
        self.sleep = sleep
    }

    public static let live = SessionTiming(
        now: { Date() },
        sleep: { seconds in try? await Task.sleep(for: .seconds(seconds)) }
    )
}

/// Signs in to the Paizo store and hands out customer tokens for the library app.
///
/// A token is valid for fifteen minutes, and the store keeps handing out the same one, to every
/// session of the customer, until it has expired. A token can therefore arrive with little time
/// left, and signing in again does not produce a newer one.
public actor PaizoSession {
    /// A token with less than this long to live is not used to start a request; a library page
    /// takes about fifteen seconds to answer.
    static let minimumUsableLife: TimeInterval = 45
    /// Assumed life of a token whose expiry cannot be read.
    static let fallbackLifetime: TimeInterval = 600

    private let http: HTTPClient
    private let credentials: CredentialStore
    private let refusal: RefusedSignIn
    private let timing: SessionTiming
    private var endpoints: PaizoEndpoints
    private var cachedToken = ""
    private var tokenExpiry = Date.distantPast
    private var pendingRenewal: Task<String, Error>?
    /// Counts the sign-ins and forgets: a token asked for before one of them may be the old account's.
    private var generation = 0
    /// A sign-in under way: token requests wait for it, so that they ask as the new customer.
    private var signInUnderWay: Task<Void, Error>?

    /// - Parameter refusal: remembers across launches that Paizo refused the kept password. Without a default, so
    ///   that no caller forgets it.
    public init(
        http: HTTPClient,
        credentials: CredentialStore,
        refusal: RefusedSignIn,
        endpoints: PaizoEndpoints = .standard,
        timing: SessionTiming = .live
    ) {
        self.http = http
        self.credentials = credentials
        self.refusal = refusal
        self.endpoints = endpoints
        self.timing = timing
    }

    public func currentEndpoints() -> PaizoEndpoints { endpoints }

    /// Signs in with the given account, which may be another customer's than the last one. Throws
    /// `PaizoError.signInRejected` when Paizo refuses it.
    public func signIn(with account: Credentials) async throws {
        dropToken()
        let attempt = Task { try await self.signInToStore(with: account) }
        signInUnderWay = attempt
        defer {
            if signInUnderWay == attempt {
                signInUnderWay = nil
            }
        }
        try await attempt.value
    }

    /// Drops the token and Paizo's cookies, which name the customer, as when the account is removed.
    public func forget() {
        dropToken()
        http.removeCookies(for: endpoints.store)
        http.removeCookies(for: endpoints.app)
    }

    private func signInToStore(with account: Credentials) async throws {
        let loginPage = endpoints.storeURL("/login.php")
        _ = try await http.send(.get(loginPage)).validated(operation: "Opening Paizo's sign-in page")
        let checkLogin = endpoints.storeURL("/login.php", query: [URLQueryItem(name: "action", value: "check_login")])
        let fields = [(name: "login_email", value: account.email), (name: "login_pass", value: account.password)]
        let response = try await http.send(.postForm(checkLogin, fields: fields)).validated(operation: "Signing in")
        guard response.finalURL?.path.contains("account.php") == true else {
            throw PaizoError.signInRejected
        }
        refusal.clear()
        await loadEndpoints()
    }

    /// A token for the library app, reused until shortly before it expires.
    public func customerToken() async throws -> String {
        if !cachedToken.isEmpty, remainingLife(until: tokenExpiry) > Self.minimumUsableLife {
            return cachedToken
        }
        return try await renewedCustomerToken(replacing: cachedToken)
    }

    /// A token to use instead of `stale`, which Paizo rejected or which is about to expire.
    /// Callers that hold the same stale token share one renewal.
    public func renewedCustomerToken(replacing stale: String) async throws -> String {
        if let signInUnderWay {
            _ = try? await signInUnderWay.value
        }
        if !cachedToken.isEmpty, cachedToken != stale {
            return cachedToken
        }
        let started = generation
        let renewal = pendingRenewal ?? startRenewal()
        defer { finish(renewal) }
        let token: String
        do {
            token = try await renewal.value
        } catch where generation != started {
            // The renewal was canceled, or failed for the old account: the new one asks afresh.
            return try await renewedCustomerToken(replacing: stale)
        }
        guard generation == started else {
            // Signed in again, or forgotten, while the token was on its way.
            return try await renewedCustomerToken(replacing: stale)
        }
        cachedToken = token
        tokenExpiry = TokenClaims.expiry(of: token) ?? timing.now().addingTimeInterval(Self.fallbackLifetime)
        return token
    }

    private func startRenewal() -> Task<String, Error> {
        let renewal = Task { try await self.fetchToken() }
        pendingRenewal = renewal
        return renewal
    }

    private func finish(_ renewal: Task<String, Error>) {
        if pendingRenewal == renewal {
            pendingRenewal = nil
        }
    }

    /// Also cancels a renewal on its way, which could sign the old account in again by itself.
    private func dropToken() {
        generation += 1
        pendingRenewal?.cancel()
        pendingRenewal = nil
        cachedToken = ""
        tokenExpiry = .distantPast
    }

    /// Asks the store for a token. When the store hands out one that is about to expire, waits
    /// until it has, because only then does the store issue the next one.
    private func fetchToken() async throws -> String {
        let token = try await obtainToken()
        guard let expiry = TokenClaims.expiry(of: token) else { return token }
        let remaining = remainingLife(until: expiry)
        guard remaining <= Self.minimumUsableLife else { return token }
        await timing.sleep(max(0, remaining) + 2)
        return try await obtainToken()
    }

    /// The store's current token, signing in first when the store session is not signed in. The one place that
    /// sends the kept password: once Paizo has refused it, it asks for nothing until the user signs in again.
    private func obtainToken() async throws -> String {
        guard !refusal.isSet else { throw PaizoError.keptPasswordRefused }
        if let token = try await requestToken() {
            return token
        }
        guard let account = credentials.load(), account.isComplete else {
            throw PaizoError.credentialsMissing
        }
        try await signInWithKept(account)
        guard let token = try await requestToken() else {
            throw PaizoError.unexpectedResponse(operation: "Requesting the customer token")
        }
        return token
    }

    private func signInWithKept(_ account: Credentials) async throws {
        let started = generation
        do {
            try await signInToStore(with: account)
        } catch PaizoError.signInRejected {
            // Not when the user has signed in meanwhile: the refusal was the old password's.
            if generation == started {
                refusal.set()
            }
            throw PaizoError.keptPasswordRefused
        }
    }

    private func remainingLife(until expiry: Date) -> TimeInterval {
        expiry.timeIntervalSince(timing.now())
    }

    /// The token, or nil when the store session is not signed in.
    private func requestToken() async throws -> String? {
        let query = [URLQueryItem(name: "app_client_id", value: endpoints.appID)]
        let response = try await http.send(.get(endpoints.storeURL("/customer/current.jwt", query: query)))
        let token = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let looksLikeToken = token.split(separator: ".").count == 3 && !token.contains("<")
        return response.isSuccess && looksLikeToken ? token : nil
    }

    private func loadEndpoints() async {
        guard let response = try? await http.send(.get(endpoints.storeURL("/library/"))), response.isSuccess else {
            return
        }
        endpoints = endpoints.applying(libraryPageHTML: response.text)
    }
}

/// Reads claims from a JSON Web Token without verifying it; the token is only passed on.
enum TokenClaims {
    static func expiry(of token: String) -> Date? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let seconds = claims["exp"] as? Double
        else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}
