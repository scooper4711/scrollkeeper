import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// A DriveThruRPG key doesn't say whose it is: a full listing decides, by one package in common (#185).
@MainActor
@Suite(.timeLimit(.minutes(1))) struct DriveThruAccountChangeTests {
    private let harness = StoreHarness()
    private let provider = FakeProvider(library: DriveThruAccountChangeTests.first)
    private static let first = [FakeProvider.entitlement("First Book", sku: "DT1"),
                                FakeProvider.entitlement("Second Book", sku: "DT2")]
    private static let others = [FakeProvider.entitlement("Other Book", sku: "DT8"),
                                 FakeProvider.entitlement("Another Book", sku: "DT9")]
    private var key: Credentials { .applicationKey(FakeProvider.acceptedKey) }

    init() {
        harness.otherProviders[.driveThruRPG] = provider
        harness.paizo.http.on(FakeProvider.downloadHost, text: "%PDF-other")
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey("OLD-KEY"))
    }

    @Test func aListingWithNothingInCommonIsAnotherAccounts() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("DT1", in: store)
        provider.library = Self.others

        try await store.signIn(to: .driveThruRPG, with: key)
        await store.waitUntilIdle()

        #expect(titles(in: store) == ["DT8", "DT9"])
        #expect(provider.keptWhenForgetting == [["DT8", "DT9"]])
        #expect(store.formerFiles.map(\.path) == [harness.path(of: file, in: store)] && store.tellsOfFormerFiles)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(await harness.makeSyncedStore().formerFiles.count == 1)
    }

    @Test func onePackageInCommonIsTheSameAccount() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("DT1", in: store)
        provider.library = [Self.others[0], Self.first[1]]

        try await store.signIn(to: .driveThruRPG, with: key)
        await store.waitUntilIdle()

        #expect(titles(in: store) == ["DT2", "DT8"])
        #expect(provider.keptWhenForgetting.isEmpty && store.formerFiles.isEmpty)
    }

    /// Were the first page added to the old titles, the next listing would find it in common and take the account
    /// for the same one.
    @Test func aListingThatIsCutOffMixesNothingAndTheNextOneDecides() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("DT1", in: store)
        provider.library = Self.others
        provider.cutsListingsOff = true
        try await store.signIn(to: .driveThruRPG, with: key)
        await store.waitUntilIdle()
        #expect(titles(in: store) == ["DT1", "DT2"])
        #expect(store.syncs[.driveThruRPG]?.failure.isEmpty == false && store.formerFiles.isEmpty)
        provider.cutsListingsOff = false

        let relaunched = await harness.makeSyncedStore()

        #expect(titles(in: relaunched) == ["DT8", "DT9"])
        #expect(relaunched.formerFiles.count == 1)
    }

    /// It could be a mistake of the store's, and what is known of books taken off sale can't be had again.
    @Test func anEmptyListingForgetsNoDetailsAndOffersNothing() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("DT1", in: store)
        provider.library = []
        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()
        #expect(provider.keptWhenForgetting.isEmpty && store.formerFiles.isEmpty)

        provider.library = Self.first
        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()

        #expect(titles(in: store) == ["DT1", "DT2"] && store.formerFiles.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aListThatCanNotBeNotedStaysAndTheReasonIsShown() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("DT1", in: store)
        let blocked = harness.environment.dataDirectory.appending(path: FormerDownloads.fileName)
        try FileManager.default.createDirectory(at: blocked.appending(path: "in the way"),
                                                withIntermediateDirectories: true)
        provider.library = Self.others

        try await store.signIn(to: .driveThruRPG, with: key)
        await store.waitUntilIdle()

        #expect(titles(in: store) == ["DT1", "DT2"])
        #expect(store.syncs[.driveThruRPG]?.failure == LibraryOwners.listNotReplaced)
        #expect(!harness.settings.hasCompletedFullSync(for: .driveThruRPG))
    }

    @Test func thePaizoListHasNoPartInIt() async throws {
        let store = await harness.makeSyncedStore()
        let paizos = try await harness.download("PZO2E", in: store)
        provider.library = Self.others

        try await store.signIn(to: .driveThruRPG, with: key)
        await store.waitUntilIdle()

        #expect(store.item(id: "PZO1E") != nil && store.item(id: "PZO2E") != nil)
        #expect(store.formerFiles.isEmpty && FileManager.default.fileExists(atPath: paizos.path))
    }

    private func titles(in store: LibraryStore) -> [String] {
        store.items.map(\.id).filter { $0.hasPrefix("DT") }.sorted()
    }
}
