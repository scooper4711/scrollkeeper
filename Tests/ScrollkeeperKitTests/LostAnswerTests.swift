import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// Paizo may refuse a password without the app hearing of it. So after two sign-ins without an answer, the kept
/// password waits until the user asks for something, and then goes out once more (tabletop-kit#262).
@MainActor
@Suite(.timeLimit(.minutes(1))) struct LostAnswerTests {
    private let harness = StoreHarness()

    @Test func aLaunchSendsItAtMostTwice() async {
        loseAnswers()
        let store = await harness.makeSyncedStore()
        #expect(signIns == 2)

        for item in store.items {
            store.checkForFileUpdates(of: item)
            await store.waitUntilIdle()
        }
        #expect(signIns == 2)
    }

    /// The count isn't stored, so each launch may send it twice again.
    @Test func threeLaunchesSendItTwiceEach() async {
        loseAnswers()
        for launch in 1...3 {
            _ = await harness.makeSyncedStore()
            #expect(signIns == 2 * launch)
        }
    }

    @Test func lookingAtDownloadedTitlesSendsItAtMostTwice() async throws {
        try await downloadEverything()
        loseAnswers()
        let store = await harness.makeSyncedStore()
        for _ in 1...3 {
            for item in store.items {
                store.checkForFileUpdates(of: item)
                await store.waitUntilIdle()
            }
        }
        #expect(signIns == 2)
    }

    @Test func eachCheckForNewTitlesSendsItOnceMore() async {
        loseAnswers()
        let store = await harness.makeSyncedStore()
        for press in 1...3 {
            store.startRefresh()
            await store.waitUntilIdle()
            #expect(signIns == 2 + press)
        }
    }

    /// Load Library and Reload Entire Library.
    @Test func eachLoadOfTheWholeLibrarySendsItOnceMoreUntilPaizoAnswers() async {
        loseAnswers()
        let store = await harness.makeSyncedStore()
        for press in 1...3 {
            store.startFullSync()
            await store.waitUntilIdle()
            #expect(signIns == 2 + press)
        }

        harness.paizo.installSignedInStore()
        store.startFullSync()
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.isEmpty)
        #expect(!store.items.isEmpty)
    }

    @Test func resumingByItselfSendsItAtMostTwiceAndATapOnceMore() async {
        let store = await harness.makeSyncedStore()
        let targets = await interruptedDownloads(in: store)
        loseAnswers()
        for _ in 1...3 {
            store.resumeInterruptedDownloads()
            await store.waitForDownloads()
        }
        #expect(signIns == 2)

        store.download(targets[0])
        await store.waitForDownloads()
        #expect(signIns == 3)
        store.retryDownload(targets[0])
        await store.waitForDownloads()
        #expect(signIns == 4)
    }

    @Test func afterwardTheLibrarySaysPaizoDidNotAnswer() async {
        loseAnswers()
        let store = await harness.makeSyncedStore()
        store.startFullSync(of: .paizo)
        await store.waitUntilIdle()

        #expect(signIns == 2)
        #expect(store.syncs[.paizo]?.failure == PaizoError.signInUnanswered.localizedDescription)
        #expect(harness.settingsStorage.object(forKey: "paizoRefusedSignIn") == nil)
    }

    @Test func aSignInPageThatDoesNotOpenDoesNotCount() async {
        loseAnswers()
        harness.paizo.http.on("GET https://store.paizo.com/login.php", text: "", status: 503)
        let store = await harness.makeSyncedStore()
        for _ in 1...3 {
            store.startFullSync(of: .paizo)
            await store.waitUntilIdle()
        }
        #expect(signIns == 0)

        harness.paizo.installSignedInStore()
        store.startFullSync(of: .paizo)
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.isEmpty)
        #expect(!store.items.isEmpty)
    }

    private var signIns: Int { harness.paizo.http.count(of: "check_login") }

    private func loseAnswers() {
        harness.paizo.http.on("GET https://store.paizo.com/customer/current.jwt", text: "<html></html>")
        harness.paizo.http.on("POST https://store.paizo.com/login.php?action=check_login") { _ in
            throw URLError(.timedOut)
        }
    }

    /// Downloads whose connection dropped, and a token that has lapsed since.
    private func interruptedDownloads(in store: LibraryStore) async -> [DownloadTarget] {
        harness.paizo.http.on("https://s3.example/signed") { _ in throw URLError(.networkConnectionLost) }
        let targets = store.items.map { store.locator.target(for: $0.editions[0], in: $0) }
        targets.forEach(store.download)
        await store.waitForDownloads()
        harness.paizo.http.on("POST https://app.paizo.com/api/library/download", text: "", status: 500)
        return targets
    }

    /// A complete library with every title downloaded, last checked long ago.
    private func downloadEverything() async throws {
        let store = await harness.makeSyncedStore()
        for item in store.items {
            store.download(store.locator.target(for: item.editions[0], in: item))
        }
        await store.waitForDownloads()
        #expect(store.downloadedItemIDs.count == 2)
        harness.clock.advance(by: 60 * UpdateCheckPolicy.day)
    }
}
