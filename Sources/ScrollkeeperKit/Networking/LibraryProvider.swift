import Foundation
import TablesideAccounts

/// What the store needs from one source's library: signing in, listing it and downloading from it.
///
/// Each `LibrarySource` the app supports has one. The store keeps their state apart (account, sync,
/// downloads), so that adding a store means adding a provider, not changing the store.
public protocol LibraryProvider: FileStatusLookup {
    var source: LibrarySource { get }

    /// At most this many of the source's downloads run at once, within the store's overall limit.
    var maximumConcurrentDownloads: Int { get }

    /// True when the source can say, one edition at a time, whether a file has changed
    /// (`fetchFileStatus(packageID:)`). Sources that can't learn of changes from their listing instead.
    var supportsFileStatusLookups: Bool { get }

    /// Checks the account with the source in a session of its own, so that a session already signed in can't
    /// pass it (Update Password…). The working session stays as it is, whatever the answer. Throws when the source
    /// refuses the account.
    func checkSignIn(with credentials: Credentials) async throws

    /// Signs the working session in with an account `checkSignIn(with:)` accepted and the app now keeps.
    func signIn(with credentials: Credentials) async throws

    /// Lists the whole library, asking for at most `pagesAtOnce` pages at a time where the source allows it.
    func fetchAll(pagesAtOnce: Int, onPage: @escaping SyncPageHandler) async throws

    /// Lists only what is new since `knownIDs` were fetched.
    func fetchNew(knownIDs: Set<String>, onPage: @escaping SyncPageHandler) async throws

    /// An address the file can be downloaded from without further authentication.
    func downloadURL(for file: RemoteFile) async throws -> URL

    /// What the source itself knows about the titles with these keys, for those the Paizo store doesn't know.
    func productMetadata(forKeys keys: [String]) async -> [ProductMetadata]

    /// Ends the working session, at Sign Out and when another account signs in.
    func endSession() async

    /// Deletes what the source keeps of the library beside the catalog, except of the titles with these keys, when
    /// another account has replaced it or the library is removed. Not for a new key alone: that is usually the same
    /// account's, and the details of books taken off sale can't be had again.
    func forgetLibrary(keeping titleKeys: Set<String>) async
}

extension LibraryProvider {
    /// Paizo's titles are described by its store alone.
    public func productMetadata(forKeys keys: [String]) async -> [ProductMetadata] { [] }

    public func endSession() async { /* For sources without a session. */ }
}

/// A store was asked for something but this version can't talk to it, or doesn't know where an edition came from.
public struct SourceUnavailableError: Error, Equatable, LocalizedError {
    public let operation: String
    /// The store's name, as `LibrarySource.label` gives it.
    public let store: String

    public init(operation: String, store: String) {
        self.operation = operation
        self.store = store
    }

    public var errorDescription: String? {
        "\(operation) failed: this version of Scrollkeeper can't reach \(store)."
    }
}

/// The paizo.com library: `PaizoSession`, `CatalogSynchronizer` and `LibraryCatalogClient`.
public struct PaizoProvider: LibraryProvider {
    public let session: PaizoSession
    public let catalog: LibraryCatalogClient

    /// Makes the HTTP client of a sign-in checked on its own: one with no cookies of the working session's.
    private let makeCheckingHTTP: @Sendable () -> HTTPClient

    /// - Parameter checkingHTTP: makes the client `checkSignIn(with:)` uses; by default `http` itself, for
    ///   clients that keep no cookies (tests, the demo).
    public init(
        http: HTTPClient, password: KeptPassword,
        checkingHTTP: (@Sendable () -> HTTPClient)? = nil
    ) {
        session = PaizoSession(http: http, password: password)
        catalog = LibraryCatalogClient(http: http, session: session)
        makeCheckingHTTP = checkingHTTP ?? { http }
    }

    public var source: LibrarySource { .paizo }

    public var maximumConcurrentDownloads: Int { LibraryStore.maximumConcurrentDownloads }

    public var supportsFileStatusLookups: Bool { true }

    /// Signs in through a session of its own, with no cookies: Paizo might take the working session's cookies
    /// for a sign-in whatever password was sent.
    public func checkSignIn(with credentials: Credentials) async throws {
        let checking = PaizoSession(
            http: makeCheckingHTTP(),
            // A password just typed: a refusal of it says nothing about the kept one.
            password: KeptPassword(store: InMemoryCredentialStore(),
                                   refusals: SettingsStore.inMemory().signInRefusals(by: .paizo)),
            endpoints: await session.currentEndpoints()
        )
        try await checking.signIn(with: credentials)
    }

    public func signIn(with credentials: Credentials) async throws {
        try await session.signIn(with: credentials)
    }

    /// Forgets the session's token and cookies, so that the next account signed in gets a library of its own.
    public func endSession() async {
        await session.forget()
    }

    /// Paizo's library is in the catalog alone.
    public func forgetLibrary(keeping titleKeys: Set<String>) async { /* Nothing beside the catalog. */ }

    public func fetchAll(pagesAtOnce: Int, onPage: @escaping SyncPageHandler) async throws {
        try await CatalogSynchronizer(client: catalog, pagesAtOnce: pagesAtOnce).fetchAll(onPage: onPage)
    }

    public func fetchNew(knownIDs: Set<String>, onPage: @escaping SyncPageHandler) async throws {
        try await CatalogSynchronizer(client: catalog).fetchNew(knownIDs: knownIDs, onPage: onPage)
    }

    public func downloadURL(for file: RemoteFile) async throws -> URL {
        try await catalog.signedDownloadURL(for: file)
    }

    public func fetchFileStatus(packageID: String) async throws -> FileStatus {
        try await catalog.fetchFileStatus(packageID: packageID)
    }
}
