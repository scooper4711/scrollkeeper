import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// A DriveThruRPG key that never left the device doesn't count as sent (tabletop-kit#295).
@MainActor
@Suite(.timeLimit(.minutes(1))) struct UnsentKeyTests {
    private let harness = StoreHarness(account: nil)
    private let fake: FakeDriveThru

    init() {
        fake = FakeDriveThru(http: harness.paizo.http)
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))
        fake.installSignIn()
        fake.installLibrary([
            FakeDriveThru.item(orderProductID: "9001", productID: "370048", name: "The Sunken Vault")
        ])
        fake.installProducts([:])
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost])
    func howeverOftenTheStoreWasOutOfReachTheNextTrySignsIn(code: URLError.Code) async {
        fail(with: code) { $0 }
        let store = await harness.makeSyncedStore()
        await syncByItself(store, times: 3)
        #expect(store.syncs[.driveThruRPG]?.failure == FailureMessage.text(for: URLError(code), from: .driveThruRPG))
        #expect(attempts > 2, "more than may go out without an answer")

        fake.installSignIn()
        await syncByItself(store, times: 1)

        #expect(store.visibleSyncs.isEmpty && store.items.count == 1)
    }

    @Test(arguments: [URLError.Code.timedOut, .networkConnectionLost])
    func aFailureThatCanComeAfterSendingCounts(code: URLError.Code) async {
        fail(with: code) { $0 }
        let store = await harness.makeSyncedStore()
        await syncByItself(store, times: 3)
        #expect(attempts == 2)
    }

    /// The first server had the key by then.
    @Test func aRedirectToAServerOutOfReachCounts() async {
        fail(with: .cannotFindHost) { _ in URL(string: "https://elsewhere.example/auth_key") }
        let store = await harness.makeSyncedStore()
        await syncByItself(store, times: 3)
        #expect(attempts == 2)
    }

    // MARK: Helpers

    private var attempts: Int { harness.paizo.http.count(of: "auth_key") }

    /// Syncs as the app does without a button of the user's, which would allow one more try.
    private func syncByItself(_ store: LibraryStore, times: Int) async {
        for _ in 0..<times {
            store.startFullSync(of: .driveThruRPG)
            await store.waitUntilIdle()
        }
    }

    /// Every sign-in fails with `code` at the address that `failingURL` makes of the request's.
    private func fail(with code: URLError.Code, at failingURL: @escaping @Sendable (URL) -> URL?) {
        harness.paizo.http.on("POST \(FakeDriveThru.api)auth_key") { request in
            var details: [String: Any] = [:]
            details[NSURLErrorFailingURLErrorKey] = request.url.flatMap(failingURL)
            throw URLError(code, userInfo: details)
        }
    }
}
