import Foundation
import Testing
@testable import ScrollkeeperKit
import TablesideAccounts

@Suite struct FailureMessageTests {
    @Test func unreadablePagesAndAnswersMeanTheSiteChanged() {
        let errors: [Error] = [
            PayloadError.entitlementsMissing,
            PaizoError.unexpectedResponse(operation: "Loading library page 1"),
            PaizoError.http(operation: "Opening Paizo's sign-in page", status: 404)
        ]
        for error in errors {
            #expect(FailureMessage.isSiteChange(error))
            #expect(FailureMessage.text(for: error) == FailureMessage.siteChanged)
        }
    }

    /// One unreadable answer is more often a hiccup than a change, so the words say to try again first.
    @Test func siteChangeSaysToTryAgainBeforeBlamingAChange() throws {
        let text = FailureMessage.siteChanged
        let tryAgain = try #require(text.range(of: "try again"))
        let changed = try #require(text.range(of: "may have changed"))
        #expect(tryAgain.lowerBound < changed.lowerBound)
        #expect(text.contains("App Store"))
        #expect(!text.contains("Check for Updates"))
    }

    @Test func offlineAndSlowNetworksEachGetTheirOwnMessage() {
        let offline = FailureMessage.text(for: URLError(.notConnectedToInternet))
        let silent = FailureMessage.text(for: URLError(.timedOut))
        #expect(FailureMessage.text(for: URLError(.networkConnectionLost)) == silent)
        #expect(offline.contains("not connected to the internet"))
        #expect(silent.contains("did not answer"))
        #expect(!FailureMessage.isSiteChange(URLError(.timedOut)))
    }

    @Test func paizoBeingDownIsNotASiteChange() {
        let error = PaizoError.http(operation: "Signing in", status: 503)
        #expect(!FailureMessage.isSiteChange(error))
        #expect(FailureMessage.text(for: error).contains("not working right now"))
    }

    @Test func otherFailuresKeepTheirOwnWords() {
        #expect(FailureMessage.text(for: PaizoError.signInRejected) == PaizoError.signInRejected.errorDescription)
        #expect(FailureMessage.text(for: URLError(.badURL)) == URLError(.badURL).localizedDescription)
    }
}

@MainActor
@Suite struct SignInFailureTests {
    private let harness = StoreHarness(account: nil)

    /// Why signing in failed; empty when it didn't.
    private func failureMessage(password: String = FakePaizo.account.password) async -> String {
        let store = await harness.makeSyncedStore()
        do {
            try await store.signIn(to: .paizo, with: Credentials(email: FakePaizo.account.email, password: password))
            return ""
        } catch {
            return error.localizedDescription
        }
    }

    @Test func changedSignInPageSaysThatThePaizoSiteChanged() async {
        harness.paizo.http.on("GET https://store.paizo.com/login.php", text: "gone", status: 404)
        #expect(await failureMessage() == FailureMessage.siteChanged)
    }

    @Test func paizoBeingDownSaysSo() async {
        harness.paizo.http.on("GET https://store.paizo.com/login.php", text: "", status: 503)
        #expect(await failureMessage().contains("not working right now"))
    }

    @Test func noNetworkSaysSo() async {
        harness.paizo.http.on("GET https://store.paizo.com/login.php") { _ in throw URLError(.notConnectedToInternet) }
        #expect(await failureMessage().contains("not connected to the internet"))
    }

    @Test func wrongPasswordStillSaysPaizoDidNotAcceptIt() async {
        #expect(await failureMessage(password: "wrong") == PaizoError.signInRejected.errorDescription)
    }

    @Test func aLibraryPageThatCannotBeReadEndsTheSyncWithTheSiteChangedMessage() async {
        let signedIn = StoreHarness()
        signedIn.paizo.http.on("GET https://app.paizo.com/customer-library", text: "<html>redesigned</html>")

        let store = await signedIn.makeSyncedStore()

        #expect(!store.sync.isRunning)
        #expect(store.sync.failure == FailureMessage.siteChanged)
    }
}
