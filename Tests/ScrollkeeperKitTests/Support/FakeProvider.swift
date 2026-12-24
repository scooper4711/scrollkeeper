import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts

/// A second store for tests of more than one source: it lists `library` in one page, accepts `acceptedKey` and
/// hands out download links on `FakeProvider.downloadHost`.
///
/// `@unchecked Sendable`: all mutable state is guarded by `lock`.
final class FakeProvider: LibraryProvider, @unchecked Sendable {
    static let downloadHost = "downloads.fake-store.invalid"
    static let acceptedKey = "TEST-APPLICATION-KEY"

    let source: LibrarySource
    let maximumConcurrentDownloads: Int
    var supportsFileStatusLookups: Bool { false }

    private let lock = NSLock()
    private var listed: [Entitlement]
    private var lookups: [String] = []
    private var gate: Gate?
    private var isCutOff = false
    private var kept: [Set<String>] = []

    init(source: LibrarySource = .driveThruRPG, library: [Entitlement], maximumConcurrentDownloads: Int = 2) {
        self.source = source
        listed = library
        self.maximumConcurrentDownloads = maximumConcurrentDownloads
    }

    /// The entitlements the next listing returns.
    var library: [Entitlement] {
        get { lock.withLock { listed } }
        set { lock.withLock { listed = newValue } }
    }

    /// When set, listings wait until it opens, and a listing canceled meanwhile then ends.
    var listingGate: Gate? {
        get { lock.withLock { gate } }
        set { lock.withLock { gate = newValue } }
    }

    /// When true, a listing gives one title and then loses its connection.
    var cutsListingsOff: Bool {
        get { lock.withLock { isCutOff } }
        set { lock.withLock { isCutOff = newValue } }
    }

    /// The title keys each `forgetLibrary(keeping:)` spared.
    var keptWhenForgetting: [Set<String>] { lock.withLock { kept } }

    func forgetLibrary(keeping titleKeys: Set<String>) async {
        lock.withLock { kept.append(titleKeys) }
    }

    /// The package identifiers the store was asked about, which it should never be.
    var fileStatusLookups: [String] { lock.withLock { lookups } }

    func checkSignIn(with credentials: Credentials) async throws {
        guard credentials.password == Self.acceptedKey else { throw PaizoError.signInRejected }
    }

    func signIn(with credentials: Credentials) async throws {
        try await checkSignIn(with: credentials)
    }

    func fetchAll(pagesAtOnce: Int, onPage: @escaping SyncPageHandler) async throws {
        await listingGate?.wait()
        try Task.checkCancellation()
        let all = library
        if cutsListingsOff {
            await onPage(SyncPage(entitlements: Array(all.prefix(1)), fetchedCount: 1, totalCount: all.count,
                                  pageNumber: 1))
            throw URLError(.networkConnectionLost)
        }
        await onPage(SyncPage(entitlements: all, fetchedCount: all.count, totalCount: all.count, pageNumber: 1))
    }

    func fetchNew(knownIDs: Set<String>, onPage: @escaping SyncPageHandler) async throws {
        let fresh = library.filter { !knownIDs.contains($0.packageID) }
        await onPage(SyncPage(entitlements: fresh, fetchedCount: fresh.count, totalCount: library.count, pageNumber: 1))
    }

    func downloadURL(for file: RemoteFile) async throws -> URL {
        URL(string: "https://\(Self.downloadHost)/\(file.fileName)") ?? URL(filePath: "/")
    }

    func fetchFileStatus(packageID: String) async throws -> FileStatus {
        lock.withLock { lookups.append(packageID) }
        return FileStatus(packageID: packageID, dateUpdated: nil, fileName: "", filePath: "")
    }

    /// An entitlement of this store's, with a file and a SKU of its own.
    static func entitlement(_ name: String, sku: String) -> Entitlement {
        var entitlement = Fixtures.entitlement(name, sku: sku, file: name.lowercased() + ".pdf")
        entitlement.packageID = "fake-" + sku
        entitlement.source = .driveThruRPG
        entitlement.checksum = "0123456789abcdef"
        return entitlement
    }
}

/// Holds back whoever waits on it until it is opened.
actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}
