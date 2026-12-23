import Foundation
@testable import ScrollkeeperKit
import Testing

/// A refresh that is cut off after its first page keeps that page. The next refresh would find nothing new there and
/// stop, so it lists the whole library instead (#177).
@MainActor
@Suite struct CutOffRefreshTests {
    private let harness = StoreHarness()
    /// Four new titles, which fill two pages.
    private let bundle = (1...4).map {
        Fixtures.record(id: "new\($0)", name: "Pathfinder Bounty #\($0) PDF", sku: "PZO1\($0)E")
    }

    @Test func theNextRefreshFindsTheRest() async {
        let store = await storeWithACutOffRefresh()
        #expect(store.items.count == 4)
        #expect(!store.sync.failure.isEmpty)

        restoreSecondPage()
        store.startRefresh()
        await store.waitUntilIdle()

        #expect(store.items.count == 6)
        #expect(store.sync.failure.isEmpty)
        #expect(isKnownToTheEnd)
    }

    @Test func theNextLaunchFindsTheRest() async {
        _ = await storeWithACutOffRefresh()

        restoreSecondPage()
        let relaunched = await harness.makeSyncedStore()

        #expect(relaunched.items.count == 6)
        #expect(isKnownToTheEnd)
    }

    /// The system can end the app in the middle of a refresh, when no code runs at its end.
    @Test func theGapIsNotedWhileTheRefreshStillRuns() async {
        let settings = harness.settings
        let notedInTime = Counter()

        _ = await storeWithACutOffRefresh {
            if !settings.hasCompletedFullSync(for: .paizo) { notedInTime.increment() }
        }

        #expect(notedInTime.current > 0)
    }

    @Test func aRefreshThatFindsNothingBeforeItFailsLeavesNoGap() async {
        let store = await harness.makeSyncedStore()
        harness.paizo.http.on(page(1), text: "", status: 500)

        store.startRefresh()
        await store.waitUntilIdle()

        #expect(!store.sync.failure.isEmpty)
        #expect(isKnownToTheEnd)
    }

    @Test func aRefreshThatRunsToItsEndIsNotFollowedByAFullSync() async {
        let store = await harness.makeSyncedStore()
        harness.paizo.installLibrary(records: bundle + StoreHarness.records)
        store.startRefresh()
        await store.waitUntilIdle()
        #expect(store.items.count == 6)
        #expect(isKnownToTheEnd)

        let asked = harness.paizo.http.count(of: "customer-library")
        store.startRefresh()
        await store.waitUntilIdle()

        #expect(harness.paizo.http.count(of: "customer-library") == asked + 1)
    }

    /// Files are checked for updates only in a library that is known to the end.
    @Test func filesAreNotCheckedForUpdatesWhileTitlesAreMissing() async throws {
        let lookup = "/api/library/entitlement/customer/"
        harness.paizo.installFileStatus(updated: ["map": ""])
        let store = await storeWithACutOffRefresh()
        let item = try #require(store.item(id: "PZO2E"))
        store.download(store.locator.target(for: try #require(item.editions.first), in: item))
        await store.waitForDownloads()
        harness.clock.advance(by: 2 * UpdateCheckPolicy.day)

        store.checkForFileUpdates()
        await store.waitUntilIdle()
        #expect(harness.paizo.http.count(of: lookup) == 0)

        harness.settings.markFullSyncCompleted(for: .paizo)
        store.checkForFileUpdates()
        await store.waitUntilIdle()
        #expect(harness.paizo.http.count(of: lookup) == 1)
    }

    private var isKnownToTheEnd: Bool { harness.settings.hasCompletedFullSync(for: .paizo) }

    /// The library page's address, as the fake Paizo matches it.
    private func page(_ number: Int) -> String {
        "https://app.paizo.com/customer-library?token=\(FakePaizo.token)&page=\(number)"
    }

    /// A synced store whose refresh got the first page of the bundle, and a server error for the second.
    private func storeWithACutOffRefresh(
        whenAskedForTheSecondPage note: @escaping @Sendable () -> Void = {}
    ) async -> LibraryStore {
        let store = await harness.makeSyncedStore()
        #expect(isKnownToTheEnd)
        harness.paizo.installLibrary(records: bundle + StoreHarness.records)
        harness.paizo.http.on(page(2)) { request in
            note()
            return HTTPResponse(data: Data(), statusCode: 500, finalURL: request.url)
        }
        store.startRefresh()
        await store.waitUntilIdle()
        return store
    }

    private func restoreSecondPage() {
        let records = Array(bundle[2...])
        harness.paizo.http.on(page(2), text: Fixtures.libraryPageHTML(records: records, count: 7))
    }
}
