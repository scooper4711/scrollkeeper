import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// The lists of titles written for other apps (`scrollkeeper://index`) go with the library they were made from.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct ForgottenTitleIndexTests {
    private let harness = StoreHarness()
    private let paizo: TwoCustomerPaizo
    private let provider = FakeProvider(library: [FakeProvider.entitlement("Third Party Book", sku: "DT1")])

    init() {
        paizo = TwoCustomerPaizo(http: harness.paizo.http)
    }

    @Test func removingTheLibraryRemovesThem() async throws {
        let store = await harness.makeSyncedStore()
        let lists = try await writeLists(of: store)

        try await store.removeLibrary(AlsoRemoved())

        #expect(remaining(lists).isEmpty)
    }

    @Test func anotherPaizoAccountRemovesThem() async throws {
        let store = await harness.makeSyncedStore()
        let lists = try await writeLists(of: store)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(remaining(lists).isEmpty)
    }

    @Test func anotherPaizoAccountBesideDriveThruRPGRemovesThem() async throws {
        addDriveThruRPG()
        let store = await harness.makeSyncedStore()
        let lists = try await writeLists(of: store)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.item(id: "DT1") != nil)
        #expect(remaining(lists).isEmpty)
    }

    @Test func anotherDriveThruRPGAccountRemovesThem() async throws {
        addDriveThruRPG()
        let store = await harness.makeSyncedStore()
        let lists = try await writeLists(of: store)
        provider.library = [FakeProvider.entitlement("Other Book", sku: "DT9")]

        try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeProvider.acceptedKey))
        await store.waitUntilIdle()

        #expect(store.item(id: "DT9") != nil && store.item(id: "DT1") == nil)
        #expect(remaining(lists).isEmpty)
    }

    @Test func oneThatCanNotBeDeletedKeepsNothingElseAndIsSaid() async throws {
        let store = await harness.makeSyncedStore()
        let lists = try await writeLists(of: store)
        try setListsDeletable(false)
        defer { try? setListsDeletable(true) }

        await #expect(throws: SignInFailure(message: LibraryOwners.libraryNotRemoved)) {
            try await store.removeLibrary(AlsoRemoved())
        }

        #expect(remaining(lists) == lists)
        #expect(store.items.isEmpty && !store.hasAnyAccount)
        let data = harness.environment.dataDirectory
        let left = try FileManager.default.contentsOfDirectory(atPath: data.path)
        #expect(!left.contains("catalog.json") && !left.contains("metadata.json"))
        #expect(!left.contains(LibraryOwners.fileName))
    }

    @Test(arguments: [LibrarySource.paizo, .driveThruRPG])
    func oneThatCanNotBeDeletedDoesNotStopAnotherAccount(of source: LibrarySource) async throws {
        addDriveThruRPG()
        let store = await harness.makeSyncedStore()
        let lists = try await writeLists(of: store)
        try setListsDeletable(false)
        defer { try? setListsDeletable(true) }
        provider.library = [FakeProvider.entitlement("Other Book", sku: "DT9")]

        let isPaizo = source == .paizo
        try await store.signIn(
            to: source, with: isPaizo ? TwoCustomerPaizo.second : .applicationKey(FakeProvider.acceptedKey)
        )
        await store.waitUntilIdle()

        #expect(remaining(lists) == lists)
        #expect(store.item(id: isPaizo ? "PZO2E" : "DT9") != nil)
        #expect(store.item(id: isPaizo ? "PZO1E" : "DT1") == nil)
        #expect(store.syncs[source]?.failure.isEmpty != false)
        #expect(harness.environment.settings.hasCompletedFullSync(for: source))
    }

    /// Versions up to 2.2.0 left them behind, so the next launch clears them.
    @Test func theNextLaunchRemovesThem() async throws {
        let lists = try await writeLists(of: await harness.makeSyncedStore())

        let relaunched = await harness.makeSyncedStore()

        #expect(remaining(lists).isEmpty)
        #expect(remaining([try await relaunched.handoffIndex(for: .pluck)]).count == 1)
    }

    /// Sign Out keeps the library (#185), and with it the lists.
    @Test func signingOutKeepsThem() async throws {
        let store = await harness.makeSyncedStore()
        let lists = try await writeLists(of: store)

        try await store.signOut(from: .paizo)
        await store.waitUntilIdle()

        #expect(remaining(lists) == lists)
    }

    private func setListsDeletable(_ isDeletable: Bool) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: isDeletable ? 0o755 : 0o555], ofItemAtPath: harness.environment.sharedDirectory.path
        )
    }

    private func addDriveThruRPG() {
        harness.otherProviders[.driveThruRPG] = provider
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey("OLD-KEY"))
    }

    private func writeLists(of store: LibraryStore) async throws -> [URL] {
        let lists = [try await store.handoffIndex(for: .pluck), try await store.handoffIndex(for: .fieldguide)]
        #expect(remaining(lists) == lists)
        return lists
    }

    private func remaining(_ lists: [URL]) -> [URL] {
        lists.filter { FileManager.default.fileExists(atPath: $0.path) }
    }
}
