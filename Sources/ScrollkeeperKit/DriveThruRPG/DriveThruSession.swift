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
    /// DriveThruRPG answers an unknown application key with 496; 401 is taken the same way.
    static let rejectingStatuses: Set<Int> = [401, 496]

    private let http: HTTPClient
    private let credentials: CredentialStore
    private let endpoints: DriveThruEndpoints
    private let timing: SessionTiming
    private var cachedToken = ""
    private var tokenExpiry = Date.distantPast
    private var pendingRenewal: Task<String, Error>?

    public init(
        http: HTTPClient,
        credentials: CredentialStore,
        endpoints: DriveThruEndpoints = .standard,
        timing: SessionTiming = .live
    ) {
        self.http = http
        self.credentials = credentials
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
        let renewal = Task { try await self.exchangeStoredKey() }
        pendingRenewal = renewal
        defer { pendingRenewal = nil }
        keep(try await renewal.value)
        return cachedToken
    }

    private func keep(_ token: String) {
        cachedToken = token
        tokenExpiry = TokenClaims.expiry(of: token) ?? timing.now().addingTimeInterval(Self.fallbackLifetime)
    }

    private func exchangeStoredKey() async throws -> String {
        guard let account = credentials.load(), account.isComplete else {
            throw DriveThruError.credentialsMissing
        }
        return try await exchange(account.password)
    }

    private func exchange(_ key: String) async throws -> String {
        let operation = "Signing in to DriveThruRPG"
        let query = [URLQueryItem(name: "applicationKey", value: key)]
        var request = URLRequest(url: endpoints.apiURL("auth_key", query: query))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let response = try await http.send(request)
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
