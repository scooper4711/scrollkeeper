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

    /// Checks the account with the source. Throws when the source refuses it.
    func signIn(with credentials: Credentials) async throws

    /// Lists the whole library, asking for at most `pagesAtOnce` pages at a time where the source allows it.
    func fetchAll(pagesAtOnce: Int, onPage: @escaping SyncPageHandler) async throws

    /// Lists only what is new since `knownIDs` were fetched.
    func fetchNew(knownIDs: Set<String>, onPage: @escaping SyncPageHandler) async throws

    /// An address the file can be downloaded from without further authentication.
    func downloadURL(for file: RemoteFile) async throws -> URL

    /// What the source itself knows about the titles with these keys, for those the Paizo store doesn't know.
    func productMetadata(forKeys keys: [String]) async -> [ProductMetadata]

    /// Deletes what the source keeps of the library beside the catalog, as when its account is removed.
    func forgetLibrary() async
}

extension LibraryProvider {
    /// Paizo's titles are described by its store alone.
    public func productMetadata(forKeys keys: [String]) async -> [ProductMetadata] { [] }

    public func forgetLibrary() async {}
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

    public init(http: HTTPClient, credentials: CredentialStore) {
        session = PaizoSession(http: http, credentials: credentials)
        catalog = LibraryCatalogClient(http: http, session: session)
    }

    public var source: LibrarySource { .paizo }

    public var maximumConcurrentDownloads: Int { LibraryStore.maximumConcurrentDownloads }

    public var supportsFileStatusLookups: Bool { true }

    public func signIn(with credentials: Credentials) async throws {
        try await session.signIn(with: credentials)
    }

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
