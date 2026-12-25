import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideAccounts
import TablesideShared

/// A `LibraryStore` wired to a fake Paizo, a temporary directory and in-memory credentials.
@MainActor
final class StoreHarness {
    let paizo = FakePaizo()
    let directory = TemporaryDirectory()
    let credentials: MemoryCredentialStore
    /// One store for every environment this harness makes, as the app has one user defaults: a relaunch keeps it.
    let settings: SettingsStore
    let settingsStorage = InMemorySettingsStorage()
    let clock = Clock()
    let trash = FakeTrash()
    /// How downloads are taken away; with `trash` unless a test sets its own.
    var removal: DownloadRemoval?
    var updateCheckPolicy = UpdateCheckPolicy.standard
    /// The free titles added to the library; none unless a test asks for them.
    var builtInTitles: [BuiltInTitle] = []
    /// True to run the store as a build in the App Group would, with a toolkit folder.
    var usesToolkitFolder = false
    /// Sources besides Paizo, for tests of more than one store.
    var otherProviders: [LibrarySource: any LibraryProvider] = [:]
    /// The accounts of those sources, set up before the store is made.
    var otherCredentials: [LibrarySource: MemoryCredentialStore] = [:]

    var toolkitFolder: URL { directory.url.appending(path: "toolkit", directoryHint: .isDirectory) }

    static let records: [[String: Any]] = [
        Fixtures.record(id: "ap-single", name: "Pathfinder Adventure PDF - Single File", sku: "PZO1E"),
        Fixtures.record(id: "ap-chapters", name: "Pathfinder Adventure PDF - File per Chapter", sku: "PZO1E",
                        file: "chapters.zip"),
        Fixtures.record(id: "map", name: "Pathfinder Flip-Mat: Carnival PDF", sku: "PZO2E", file: "map.pdf")
    ]

    init(account: Credentials? = FakePaizo.account, records: [[String: Any]] = StoreHarness.records) {
        credentials = MemoryCredentialStore(account)
        settings = SettingsStore(storage: settingsStorage)
        paizo.installSignedInStore()
        paizo.installLibrary(records: records)
        paizo.installDownloads()
        paizo.installStorefront(products: [
            "PZO1E": FakePaizo.productNode(sku: "PZO1E", name: "Pathfinder Adventure PDF")
        ])
    }

    var environment: LibraryEnvironment {
        var environment = LibraryEnvironment(
            http: paizo.http,
            credentials: credentials,
            dataDirectory: directory.url.appending(path: "data"),
            settings: settings,
            removal: removal ?? trash.removal
        )
        environment.updateCheckPolicy = updateCheckPolicy
        environment.builtInTitles = builtInTitles
        environment.now = { [clock] in clock.now }
        for (source, store) in otherCredentials {
            environment.keepAccount(of: source, in: store)
        }
        if usesToolkitFolder { environment.useToolkitFolder(toolkitFolder) }
        return environment
    }

    func makeStore() -> LibraryStore {
        let environment = environment
        let providers = LibraryStore.providers(for: environment).merging(otherProviders) { _, other in other }
        return LibraryStore(environment: environment, providers: providers)
    }

    /// A store that has loaded and finished its first sync.
    func makeSyncedStore() async -> LibraryStore {
        let store = makeStore()
        await store.start()
        await store.waitUntilIdle()
        return store
    }
}
