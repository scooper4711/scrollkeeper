import Foundation

/// The MyMiniFactory part of the library: what the user downloaded in Scrollkeeper's MyMiniFactory browser.
///
/// MyMiniFactory's API has no way to list or download purchases, and its website lets only a browser in, so
/// Scrollkeeper asks MyMiniFactory for nothing by itself: "syncing" reads the downloads kept on this device, and a
/// download happens in the browser, where the user clicks it.
public struct MyMiniFactoryProvider: LibraryProvider {
    let records: MyMiniFactoryRecords

    /// `directory` keeps the downloads (`MyMiniFactoryRecords`).
    public init(directory: URL) {
        records = MyMiniFactoryRecords(directory: directory)
    }

    public var source: LibrarySource { .myMiniFactory }

    public var maximumConcurrentDownloads: Int { 1 }

    public var supportsFileStatusLookups: Bool { false }

    /// The browser keeps the sign-in; there is nothing to check here.
    public func signIn(with credentials: Credentials) async throws {}

    public func fetchAll(pagesAtOnce: Int, onPage: @escaping SyncPageHandler) async throws {
        let entitlements = try await records.all().map(MyMiniFactoryMapping.entitlement)
        await onPage(SyncPage(
            entitlements: entitlements, fetchedCount: entitlements.count, totalCount: entitlements.count, pageNumber: 1
        ))
    }

    public func fetchNew(knownIDs: Set<String>, onPage: @escaping SyncPageHandler) async throws {
        try await fetchAll(pagesAtOnce: 1, onPage: onPage)
    }

    public func downloadURL(for file: RemoteFile) async throws -> URL {
        throw MyMiniFactoryError.downloadsInBrowser(name: file.displayName)
    }

    public func fetchFileStatus(packageID: String) async throws -> FileStatus {
        throw SourceUnavailableError(operation: "Checking \(packageID) for an update", store: source.label)
    }

    /// The names of the titles only MyMiniFactory sells.
    public func productMetadata(forKeys keys: [String]) async -> [ProductMetadata] {
        let wanted = Set(keys.filter(MyMiniFactoryMapping.isMyMiniFactoryKey))
        guard !wanted.isEmpty else { return [] }
        let downloads = (try? await records.all()) ?? []
        let described = downloads.map(MyMiniFactoryMapping.metadata).filter { wanted.contains($0.sku) }
        return Dictionary(described.map { ($0.sku, $0) }, uniquingKeysWith: { first, _ in first }).values
            .sorted { $0.sku < $1.sku }
    }

    public func forgetLibrary() async {
        await records.removeAll()
    }
}

public enum MyMiniFactoryError: Error, Equatable, LocalizedError {
    /// Scrollkeeper doesn't download from MyMiniFactory by itself.
    case downloadsInBrowser(name: String)
    /// The download held no PDF, so nothing of it was kept.
    case noPDFs(name: String)
    /// The download's edition couldn't be found in the library after it was added.
    case notListed(name: String)
    /// `myminifactory.json` is there but can't be read, as when a newer version wrote it.
    case recordsUnreadable
    /// The demo library keeps nothing of a real store.
    case notInDemo

    public var errorDescription: String? {
        switch self {
        case let .downloadsInBrowser(name):
            "Downloading \(name) failed: MyMiniFactory files are downloaded in Scrollkeeper's MyMiniFactory browser."
        case let .noPDFs(name):
            "Keeping \(name) failed: it holds no PDF, and Scrollkeeper keeps only the PDFs of MyMiniFactory downloads."
        case let .notListed(name):
            "Keeping \(name) failed: Scrollkeeper couldn't add it to the library."
        case .notInDemo:
            "Keeping a MyMiniFactory download failed: the demo library keeps nothing from a real store. Leave the "
                + "demo library to add MyMiniFactory."
        case .recordsUnreadable:
            "Reading your MyMiniFactory downloads failed: their list on this device can't be read, as when a newer "
                + "version of Scrollkeeper wrote it. It is left as it is: update Scrollkeeper to read it."
        }
    }
}

extension Credentials {
    /// What marks MyMiniFactory as added: the browser keeps the sign-in itself, so no secret is stored.
    public static let browserSignIn = Credentials(email: browserAccount, password: browserAccount)

    static let browserAccount = "browser-sign-in"
}
