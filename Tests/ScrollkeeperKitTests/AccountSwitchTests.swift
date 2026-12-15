import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// Signing in as another Paizo customer (#151): the new account's library replaces the old one's, never mixes with it.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct AccountSwitchTests {
    private let harness = StoreHarness()
    private let paizo: TwoCustomerPaizo

    init() {
        paizo = TwoCustomerPaizo(http: harness.paizo.http)
    }

    @Test func anotherAccountReplacesTheFirstOnesTitles() async throws {
        let store = await harness.makeSyncedStore()
        #expect(store.item(id: "PZO1E") != nil)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.account == .signedIn(email: TwoCustomerPaizo.second.email))
        #expect(store.item(id: "PZO2E") != nil)
        #expect(store.item(id: "PZO1E") == nil)
    }

    @Test func signingOutThenInAsAnotherAccountListsOnlyTheNewOnesTitles() async throws {
        let store = await harness.makeSyncedStore()

        try await store.signOut(from: .paizo)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.item(id: "PZO2E") != nil)
        #expect(store.item(id: "PZO1E") == nil)
        #expect(paizo.http.removedCookies.map(\.host) == ["store.paizo.com", "app.paizo.com"])
    }

    @Test func theSameAccountWithANewPasswordKeepsItsTitlesWithoutAFullSync() async throws {
        let store = await harness.makeSyncedStore()
        let pages = paizo.http.count(of: "customer-library")
        let sameAccount = Credentials(email: " GAMER@example.com", password: TwoCustomerPaizo.first.password)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.first)
        await store.waitUntilIdle()
        _ = try? await store.signIn(to: .paizo, with: sameAccount)

        #expect(store.item(id: "PZO1E") != nil)
        #expect(paizo.http.count(of: "customer-library") == pages)
        #expect(paizo.http.removedCookies.isEmpty)
    }

    @Test func anotherAccountBesideDriveThruRPGKeepsTheDriveThruRPGTitles() async throws {
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
        let book = FakeProvider.entitlement("Third Party Book", sku: "DT2")
        harness.otherProviders[.driveThruRPG] = FakeProvider(library: [book])
        let store = await harness.makeSyncedStore()

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.item(id: "DT2") != nil)
        #expect(store.item(id: "PZO2E") != nil)
        #expect(store.item(id: "PZO1E") == nil)
    }
}

/// The session's token belongs to the customer signed in last.
@Suite(.timeLimit(.minutes(1))) struct PaizoSessionAccountTests {
    private let paizo = TwoCustomerPaizo()

    @Test func signingInAsAnotherCustomerDropsTheCachedToken() async throws {
        let session = PaizoSession(http: paizo.http, credentials: MemoryCredentialStore(TwoCustomerPaizo.first))
        #expect(try await session.customerToken() == TwoCustomerPaizo.token(for: TwoCustomerPaizo.first.email))

        try await session.signIn(with: TwoCustomerPaizo.second)

        #expect(try await session.customerToken() == TwoCustomerPaizo.token(for: TwoCustomerPaizo.second.email))
    }

    @Test func aTokenOnItsWayDuringASignInIsAskedForAgain() async throws {
        let gated = GatedTokenHTTPClient(inner: paizo.http)
        let session = PaizoSession(http: gated, credentials: MemoryCredentialStore(TwoCustomerPaizo.first))
        async let token = session.customerToken()
        while paizo.http.count(of: "current.jwt") == 0 {
            await Task.yield()
        }

        try await session.signIn(with: TwoCustomerPaizo.second)
        gated.open()

        #expect(try await token == TwoCustomerPaizo.token(for: TwoCustomerPaizo.second.email))
        #expect(paizo.http.count(of: "current.jwt") == 2)
    }

    @Test func forgetDropsTheTokenAndPaizosCookies() async throws {
        let session = PaizoSession(http: paizo.http, credentials: MemoryCredentialStore(TwoCustomerPaizo.first))
        _ = try await session.customerToken()

        await session.forget()
        _ = try await session.customerToken()

        #expect(paizo.http.removedCookies.map(\.host) == ["store.paizo.com", "app.paizo.com"])
        #expect(paizo.http.count(of: "current.jwt") == 2)
    }
}

@Suite struct URLSessionCookieTests {
    @Test func removingCookiesForgetsOnlyThoseOfThatSite() throws {
        let configuration = URLSessionHTTPClient.makeConfiguration()
        let storage = try #require(configuration.httpCookieStorage)
        for domain in ["store.paizo.com", "api.drivethrurpg.com"] {
            let cookie = try #require(HTTPCookie(properties: [.domain: domain, .path: "/", .name: "s", .value: "1"]))
            storage.setCookie(cookie)
        }
        let client = URLSessionHTTPClient(configuration: configuration)

        client.removeCookies(for: try #require(URL(string: "https://store.paizo.com/login.php")))

        #expect(storage.cookies?.map(\.domain) == ["api.drivethrurpg.com"])
    }
}
