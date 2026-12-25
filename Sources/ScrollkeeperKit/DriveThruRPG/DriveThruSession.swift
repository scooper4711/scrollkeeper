import Foundation
import TablesideAccounts

/// Exchanges the user's DriveThruRPG application key for the token the library API wants, and reuses the token.
///
/// A token lives six hours (its `exp` claim). Its claims hold the customer's email, name and addresses, so it is
/// only ever passed on: never logged or stored.
public actor DriveThruSession {
    /// A token with less than this long to live is not used to start a request; a page can take a minute.
    static let minimumUsableLife: TimeInterval = 120
    /// Assumed life of a token whose expiry cannot be read.
    static let fallbackLifetime: TimeInterval = 3_600
    /// DriveThruRPG's answer to an unknown application key, as noted when this was written (2026-12-14). We know of no
    /// document of theirs that says so. Only this one is remembered (#190): nothing else
    /// may lock out a good key.
    static let refusedKeyStatus = 496
    /// Taken for a wrong key when the user enters one. Whether DriveThruRPG ever answers a key with 401 isn't known.
    static let rejectingStatuses: Set<Int> = [401, refusedKeyStatus]

    private let http: HTTPClient
    private let password: KeptPassword
    private let endpoints: DriveThruEndpoints
    private let timing: SessionTiming
    private var cachedToken = ""
    /// The token the kept key brought, until it is known that the key is still the kept one.
    private var arrivedToken = ""
    private var tokenExpiry = Date.distantPast
    private var pendingRenewal: Task<String, Error>?

    public init(
        http: HTTPClient,
        password: KeptPassword,
        endpoints: DriveThruEndpoints = .standard,
        timing: SessionTiming = .live
    ) {
        self.http = http
        self.password = password
        self.endpoints = endpoints
        self.timing = timing
    }

    /// Checks the application key and uses its token from now on. Throws `DriveThruError.signInRejected` when
    /// DriveThruRPG refuses it.
    public func signIn(with account: Credentials) async throws {
        keep(try await exchange(account.password))
    }

    /// Checks the application key without using it: the token in use stays. Throws
    /// `DriveThruError.signInRejected` when DriveThruRPG refuses it.
    public func check(_ account: Credentials) async throws {
        _ = try await exchange(account.password)
    }

    /// Drops the token, which holds the customer's email, name and addresses, as when the account is removed.
    public func forget() {
        pendingRenewal?.cancel()
        pendingRenewal = nil
        cachedToken = ""
        arrivedToken = ""
        tokenExpiry = .distantPast
    }

    /// A token, reused until shortly before it expires.
    public func token() async throws -> String {
        if !cachedToken.isEmpty, tokenExpiry.timeIntervalSince(timing.now()) > Self.minimumUsableLife {
            return cachedToken
        }
        return try await renewedToken(replacing: cachedToken)
    }

    /// A token to use instead of `stale`, which DriveThruRPG rejected or which is about to expire. Callers that
    /// hold the same stale token share one renewal.
    public func renewedToken(replacing stale: String) async throws -> String {
        if !cachedToken.isEmpty, cachedToken != stale {
            return cachedToken
        }
        if let pendingRenewal {
            return try await pendingRenewal.value
        }
        let renewal = Task { try await self.exchangeKeptKey() }
        pendingRenewal = renewal
        defer { pendingRenewal = nil }
        keep(try await renewal.value)
        return cachedToken
    }

    private func keep(_ token: String) {
        cachedToken = token
        tokenExpiry = TokenClaims.expiry(of: token) ?? timing.now().addingTimeInterval(Self.fallbackLifetime)
    }

    private func exchangeKeptKey() async throws -> String {
        do {
            try await password.signIn { try await self.answer(to: $0.password) }
        } catch let error as KeptPasswordError {
            throw DriveThruError(error)
        } catch is CancellationError where !Task.isCancelled {
            // The user entered a key or signed out meanwhile: what is kept now decides.
            return try await exchangeKeptKey()
        }
        return arrivedToken
    }

    private func answer(to key: String) async throws -> SignInAnswer {
        let request = signInRequest(with: key)
        let response: HTTPResponse
        do {
            response = try await http.send(request)
        } catch let error as URLError where error.cameBeforeSending(request) {
            throw PasswordNotSent(because: error)
        }
        guard response.statusCode != Self.refusedKeyStatus else { return .refused(saying: "") }
        arrivedToken = try token(in: response)
        return .accepted
    }

    private func exchange(_ key: String) async throws -> String {
        try token(in: try await http.send(signInRequest(with: key)))
    }

    private func signInRequest(with key: String) -> URLRequest {
        let query = [URLQueryItem(name: "applicationKey", value: key)]
        var request = URLRequest(url: endpoints.apiURL("auth_key", query: query))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func token(in response: HTTPResponse) throws -> String {
        let operation = "Signing in to DriveThruRPG"
        if Self.rejectingStatuses.contains(response.statusCode) {
            throw DriveThruError.signInRejected
        }
        let valid = try response.validatedByDriveThru(operation: operation)
        guard let answer = try? DriveThruJSON.decode(AuthRecord.self, from: valid.data), !answer.token.isEmpty else {
            throw DriveThruError.unexpectedResponse(operation: operation)
        }
        return answer.token
    }

    private struct AuthRecord: Decodable {
        let token: String
    }
}

extension DriveThruError {
    fileprivate init(_ error: KeptPasswordError) {
        self = switch error {
        case .noAccount: .credentialsMissing
        case .refused: .keptKeyRefused
        case .unanswered: .signInUnanswered
        }
    }
}

extension URLError {
    /// Failures to reach a server at all. A timeout or a lost connection can come after the request went out.
    private static let unreached: Set<Code> = [.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost]

    /// Whether `request` certainly never left the device. `URLSession` follows redirects by itself, and then the
    /// address that failed is another one, after the first server had the request. An unknown address counts as sent.
    fileprivate func cameBeforeSending(_ request: URLRequest) -> Bool {
        Self.unreached.contains(code) && failingURL != nil && failingURL == request.url
    }
}
