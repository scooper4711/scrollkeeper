import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// Try Again starts only the store that failed (#221), and a connection Paizo turns away is no wrong password.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct TryAgainTests {
    private let harness = StoreHarness()
    private let listing = "GET \(FakeDriveThru.api)order_products?"

    init() {
        let fake = FakeDriveThru(http: harness.paizo.http)
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))
        fake.installSignIn()
        fake.installLibrary([
            FakeDriveThru.item(orderProductID: "9001", productID: "370048", name: "The Sunken Vault")
        ])
        fake.installProducts([:])
    }

    @Test func afterAFailedCheckOnlyThatStoreIsAskedAgain() async {
        let store = await relaunchedTurnedAway()
        store.startRefresh()
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.map(\.source) == [.paizo])
        #expect(store.visibleSyncs.map(\.progress.canTryAgain) == [true])
        let listed = harness.paizo.http.count(of: listing)

        letIn()
        store.tryAgain(.paizo)
        #expect(store.syncs[.paizo]?.isRefresh == true)
        await store.waitUntilIdle()

        #expect(store.visibleSyncs.isEmpty)
        #expect(harness.paizo.http.count(of: listing) == listed)
    }

    @Test func aFailedReloadIsStartedAgainAsAReload() async {
        let store = await relaunchedTurnedAway()
        store.startFullSync()
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.map(\.source) == [.paizo])

        letIn()
        store.tryAgain(.paizo)
        #expect(store.syncs[.paizo]?.isRefresh == false)
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.isEmpty)
    }

    /// Paizo's 403 can come for the page or for the sign-in itself. Neither says anything about the password.
    /// The launch and Try Again send the password once each, unless the page before it didn't open.
    @Test(arguments: [(signInPage, 0), (signIn, 2)])
    func aConnectionTurnedAwayIsNoRefusedPassword(at request: String, passwordsSent: Int) async {
        turnAway(at: request)
        let store = await harness.makeSyncedStore()
        store.tryAgain(.paizo)
        await store.waitUntilIdle()

        let paizo = store.syncs[.paizo]
        #expect(paizo?.failure == PaizoError.turnedAway.localizedDescription)
        #expect(paizo?.canTryAgain == true)
        #expect(paizo?.leadsToAccounts == false)
        #expect(harness.paizo.http.count(of: "check_login") == passwordsSent)
        #expect(!harness.environment.password(of: .paizo).isRefused)
        #expect(harness.environment.password(of: .paizo).email == FakePaizo.account.email)
    }

    @Test func aRefusedPasswordOffersOnlyTheAccounts() async {
        harness.paizo.http.on(token, text: "<html></html>")
        harness.paizo.http.on(signIn) { _ in
            HTTPResponse(data: Data(), finalURL: URL(string: "https://store.paizo.com/login.php"))
        }
        let store = await harness.makeSyncedStore()

        #expect(store.syncs[.paizo]?.leadsToAccounts == true)
        #expect(store.syncs[.paizo]?.canTryAgain == false)
    }

    /// The library is complete, and the app was opened again behind a VPN: it has no token yet.
    private func relaunchedTurnedAway() async -> LibraryStore {
        _ = await harness.makeSyncedStore()
        turnAway(at: signInPage)
        return await harness.makeSyncedStore()
    }

    private func turnAway(at request: String) {
        harness.paizo.http.on(token, text: "", status: 403)
        harness.paizo.http.on(request, text: "<html>Forbidden</html>", status: 403)
    }

    /// The VPN is off.
    private func letIn() {
        harness.paizo.installSignedInStore()
    }
}

private let token = "GET https://store.paizo.com/customer/current.jwt"
private let signInPage = "GET https://store.paizo.com/login.php"
private let signIn = "POST https://store.paizo.com/login.php?action=check_login"
