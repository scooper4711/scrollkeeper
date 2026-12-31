import Foundation
@testable import ScrollkeeperKit
@testable import ScrollkeeperUI
import TablesideAccounts
import Testing

/// Stores that failed with the same words share one message (#232), and a refused sign-in never shares one.
@Suite struct SyncRowTests {
    @Test func storesThatAreOfflineShareOneRow() {
        let rows = SyncRow.rows(for: [
            failed(.paizo, URLError(.notConnectedToInternet)), failed(.driveThruRPG, URLError(.dataNotAllowed))
        ])
        #expect(rows.map(\.sources) == [[.paizo, .driveThruRPG]])
        #expect(rows.map(\.progress.canTryAgain) == [true])
        #expect(rows.map(\.tryAgainLabel) == ["Try Again, Paizo and DriveThruRPG"])
    }

    @Test func messagesThatNameTheirStoreStayApart() {
        let rows = SyncRow.rows(for: [
            failed(.paizo, URLError(.timedOut)), failed(.driveThruRPG, URLError(.timedOut))
        ])
        #expect(rows.map(\.sources) == [[.paizo], [.driveThruRPG]])
        #expect(rows.map(\.tryAgainLabel) == ["Try Again, Paizo", "Try Again, DriveThruRPG"])
    }

    @Test func aRefusedPasswordAndARefusedKeyStayApart() {
        let rows = SyncRow.rows(for: [
            failed(.paizo, PaizoError.keptPasswordRefused), failed(.driveThruRPG, DriveThruError.keptKeyRefused)
        ])
        #expect(rows.map(\.sources) == [[.paizo], [.driveThruRPG]])
        #expect(rows.allSatisfy { $0.progress.leadsToAccounts && !$0.progress.canTryAgain })
    }

    /// Even if two such messages should ever read the same.
    @Test(arguments: [PaizoError.keptPasswordRefused, .credentialsMissing])
    func aFailureThatLeadsToAccountsIsNeverShared(_ error: PaizoError) {
        let rows = SyncRow.rows(for: [failed(.paizo, error), failed(.driveThruRPG, error)])
        #expect(rows.map(\.sources) == [[.paizo], [.driveThruRPG]])
    }

    @Test func aRunningSyncHasItsOwnRow() {
        let running = SyncProgress(source: .paizo, isRunning: true)
        let offline = failed(.driveThruRPG, URLError(.notConnectedToInternet))
        #expect(SyncRow.rows(for: [running, offline]).map(\.progress) == [running, offline])
        #expect(SyncRow.rows(for: []).isEmpty)
    }

    private func failed(_ source: LibrarySource, _ error: Error) -> SyncProgress {
        var sync = SyncProgress(source: source, isRunning: true)
        sync.stop(for: error)
        return sync
    }
}

/// The shared row's Try Again, as the status bar presses it.
@MainActor
@Suite(.hangLimit) struct SharedTryAgainTests {
    private let harness = StoreHarness()
    private let driveThru: FakeDriveThru

    init() {
        driveThru = FakeDriveThru(http: harness.paizo.http)
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))
        goOffline()
    }

    @Test func itAsksEveryStoreItSpeaksFor() async throws {
        let store = await harness.makeSyncedStore()
        let shared = try #require(rows(of: store).first)
        #expect(rows(of: store).map(\.sources) == [[.paizo, .driveThruRPG]])

        harness.paizo.installSignedInStore()
        connectDriveThru()
        shared.sources.forEach(store.tryAgain)
        await store.waitUntilIdle()
        #expect(rows(of: store).isEmpty)
    }

    @Test func theStoreThatStillFailsKeepsTheMessage() async throws {
        let store = await harness.makeSyncedStore()
        let shared = try #require(rows(of: store).first)

        harness.paizo.installSignedInStore()
        shared.sources.forEach(store.tryAgain)
        await store.waitUntilIdle()

        let left = rows(of: store)
        #expect(left.map(\.sources) == [[.driveThruRPG]])
        #expect(left.first?.progress.failure == shared.progress.failure)
        #expect(left.first?.tryAgainLabel == "Try Again, DriveThruRPG")
    }

    private func rows(of store: LibraryStore) -> [SyncRow] {
        SyncRow.rows(for: store.visibleSyncs.map(\.progress))
    }

    /// As `URLSession` says it, with the address that wasn't reached: only then is the key known to be unsent.
    private func goOffline() {
        for request in ["GET https://store.paizo.com/customer/current.jwt", "GET https://store.paizo.com/login.php",
                        "POST \(FakeDriveThru.api)auth_key"] {
            harness.paizo.http.on(request) { request in
                throw URLError(.notConnectedToInternet, userInfo: [NSURLErrorFailingURLErrorKey: request.url as Any])
            }
        }
    }

    private func connectDriveThru() {
        driveThru.installSignIn()
        driveThru.installLibrary([
            FakeDriveThru.item(orderProductID: "9001", productID: "370048", name: "The Sunken Vault")
        ])
        driveThru.installProducts([:])
    }
}
