import Foundation
import TablesideAccounts

/// The DriveThruRPG library: signs in with the user's application key, lists the library, prepares downloads.
public struct DriveThruProvider: LibraryProvider {
    /// DriveThruRPG watermarks each file before it can be downloaded; two at a time is gentle enough.
    public static let concurrentDownloads = 2

    let session: DriveThruSession
    let client: DriveThruCatalogClient
    let products: DriveThruProductCatalog

    /// `directory` keeps the product details (`DriveThruProductCatalog`).
    public init(
        http: HTTPClient,
        credentials: CredentialStore,
        directory: URL,
        endpoints: DriveThruEndpoints = .standard,
        timing: SessionTiming = .live
    ) {
        session = DriveThruSession(http: http, credentials: credentials, endpoints: endpoints, timing: timing)
        client = DriveThruCatalogClient(http: http, session: session, endpoints: endpoints, timing: timing)
        products = DriveThruProductCatalog(
            client: client, resolver: DriveThruSKUResolver(storefront: StorefrontClient(http: http)),
            endpoints: endpoints, directory: directory
        )
    }

    public var source: LibrarySource { .driveThruRPG }

    public var maximumConcurrentDownloads: Int { Self.concurrentDownloads }

    /// File changes come with every listing.
    public var supportsFileStatusLookups: Bool { false }

    public func checkSignIn(with credentials: Credentials) async throws {
        try await session.check(credentials)
    }

    public func signIn(with credentials: Credentials) async throws {
        try await session.signIn(with: credentials)
    }

    public func fetchAll(pagesAtOnce: Int, onPage: @escaping SyncPageHandler) async throws {
        try await DriveThruSynchronizer(client: client, products: products).fetchAll(onPage: onPage)
    }

    /// The listing is oldest first and has no total, so finding what is new means reading all of it.
    public func fetchNew(knownIDs: Set<String>, onPage: @escaping SyncPageHandler) async throws {
        try await fetchAll(pagesAtOnce: 1, onPage: onPage)
    }

    public func downloadURL(for file: RemoteFile) async throws -> URL {
        guard let location = DriveThruFileLocation(path: file.filePath), !file.fileName.isEmpty else {
            throw DriveThruError.fileUnavailable(name: file.displayName)
        }
        return try await client.downloadURL(for: location, name: file.displayName)
    }

    public func fetchFileStatus(packageID: String) async throws -> FileStatus {
        throw SourceUnavailableError(operation: "Checking \(packageID) for an update", store: source.label)
    }

    public func productMetadata(forKeys keys: [String]) async -> [ProductMetadata] {
        await products.metadata(forKeys: keys)
    }

    public func endSession() async {
        await session.forget()
    }

    public func forgetLibrary(keeping titleKeys: Set<String>) async {
        await products.forget(keeping: titleKeys)
    }
}
