import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// Finished downloads are the user's: neither Sign Out nor another account removes them.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct DownloadsAfterSignOutTests {
    private let harness = StoreHarness()

    @Test func signingOutAndInAgainFindsTheDownloadWithoutFetchingItAgain() async throws {
        let store = await harness.makeSyncedStore()
        let target = try await download("PZO2E", in: store)

        try await store.signOut(from: .paizo)
        #expect(store.isDownloaded(target) && store.files(in: target) == [target.localURL])
        #expect(FileManager.default.fileExists(atPath: target.localURL.path))

        let relaunched = await harness.makeSyncedStore()
        #expect(FileManager.default.fileExists(atPath: target.localURL.path))
        try await relaunched.signIn(to: .paizo, with: FakePaizo.account)
        await relaunched.waitUntilIdle()

        let item = try #require(relaunched.item(id: "PZO2E"))
        #expect(relaunched.isDownloaded(relaunched.locator.target(for: item.editions[0], in: item)))
        #expect(relaunched.downloadedItemIDs.contains("PZO2E"))
        #expect(harness.paizo.http.count(of: "s3.example/signed") == 1)
    }

    @Test func anotherAccountLeavesTheFirstOnesDownloadsOnDisk() async throws {
        let paizo = TwoCustomerPaizo(http: harness.paizo.http)
        let store = await harness.makeSyncedStore()
        let target = try await download("PZO1E", in: store)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.item(id: "PZO1E") == nil)
        #expect(FileManager.default.fileExists(atPath: target.localURL.path))
        #expect(paizo.http.count(of: "s3.example/signed") == 1)
    }

    private func download(_ id: String, in store: LibraryStore) async throws -> DownloadTarget {
        let item = try #require(store.item(id: id))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.download(target)
        await store.waitForDownloads()
        #expect(store.isDownloaded(target))
        return target
    }
}
