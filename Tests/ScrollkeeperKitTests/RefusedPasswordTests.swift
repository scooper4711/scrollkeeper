import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// A password Paizo has refused is not sent again by itself: a few refusals can lock the account.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct RefusedPasswordTests {
    private let harness = StoreHarness()

    @Test func oneLaunchWithAnIncompleteListSendsItOnce() async {
        refusePassword()
        _ = await harness.makeSyncedStore()
        #expect(signIns == 1)
    }

    @Test func threeLaunchesWithAnIncompleteListSendItOnce() async {
        refusePassword()
        for _ in 1...3 { _ = await harness.makeSyncedStore() }
        #expect(signIns == 1)
    }

    @Test func threeLaunchesWithACompleteListAndDownloadsSendItOnce() async throws {
        try await downloadEverything()
        refusePassword()
        for _ in 1...3 { _ = await harness.makeSyncedStore() }
        #expect(signIns == 1)
    }

    @Test func lookingAtDownloadedTitlesSendsItOnce() async throws {
        try await downloadEverything()
        refusePassword()
        let store = await harness.makeSyncedStore()
        for _ in 1...3 {
            for item in store.items {
                store.checkForFileUpdates(of: item)
                await store.waitUntilIdle()
            }
        }
        #expect(signIns == 1)
    }

    @Test func checkingForNewTitlesDoesNotSendItAgain() async {
        refusePassword()
        let store = await harness.makeSyncedStore()
        #expect(signIns == 1)

        for _ in 1...3 {
            store.startRefresh()
            await store.waitUntilIdle()
        }
        #expect(signIns == 1)
        #expect(store.syncs[.paizo]?.failure == refusal)
    }

    @Test func tappedAndResumedDownloadsSendItOnce() async {
        let store = await harness.makeSyncedStore()
        harness.paizo.http.on("https://s3.example/signed") { _ in throw URLError(.networkConnectionLost) }
        let targets = store.items.map { store.locator.target(for: $0.editions[0], in: $0) }
        targets.forEach(store.download)
        await store.waitForDownloads()
        #expect(store.downloadJobs.allSatisfy { $0.state == .interrupted })
        // The token has lapsed meanwhile: every request with it fails.
        harness.paizo.http.on("POST https://app.paizo.com/api/library/download", text: "", status: 500)
        refusePassword()
        for _ in 1...3 {
            store.resumeInterruptedDownloads()
            await store.waitForDownloads()
            for target in targets {
                store.download(target)
                await store.waitForDownloads()
            }
        }
        #expect(signIns == 1)
        #expect(store.downloadJobs.allSatisfy { $0.state == .failed(refusal) })
    }

    @Test func aLaunchWithACompleteListSaysSo() async throws {
        try await downloadEverything()
        refusePassword()
        _ = await harness.makeSyncedStore()

        let store = await harness.makeSyncedStore()

        #expect(store.visibleSyncs.map(\.progress.failure) == [refusal])
        #expect(store.item(id: "PZO1E") != nil)
    }

    @Test func aWrongPasswordInTheFormIsSentOnceAndTheKeptOneStaysRefused() async {
        refusePassword()
        let store = await harness.makeSyncedStore()

        await #expect(throws: SignInFailure(PaizoError.signInRejected)) {
            try await store.signIn(to: .paizo, with: Credentials(email: "player@example.com", password: "wrong"))
        }
        #expect(signIns == 2)
        _ = await harness.makeSyncedStore()
        #expect(signIns == 2)
    }

    @Test func anAcceptedPasswordEndsItAndTheNextLaunchSignsInAgain() async throws {
        refusePassword()
        let store = await harness.makeSyncedStore()
        acceptPassword()
        try await store.signIn(to: .paizo, with: FakePaizo.account)
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.isEmpty)
        #expect(store.item(id: "PZO1E") != nil)

        acceptPassword()
        harness.settings.forgetFullSync(for: .paizo)
        let before = signIns
        let relaunched = await harness.makeSyncedStore()

        #expect(signIns == before + 1)
        #expect(relaunched.visibleSyncs.isEmpty)
    }

    @Test func signingOutForgetsTheRefusal() async throws {
        refusePassword()
        let store = await harness.makeSyncedStore()
        #expect(storedRefusal == true)

        try await store.signOut(from: .paizo)

        #expect(storedRefusal == nil)
    }

    @Test func aTimeoutAndAnErrorStatusAreNoRefusal() async {
        refusePassword()
        let signIn = "POST https://store.paizo.com/login.php?action=check_login"
        harness.paizo.http.on(signIn) { _ in throw URLError(.timedOut) }
        _ = await harness.makeSyncedStore()
        #expect(signIns > 0)
        #expect(storedRefusal == nil)

        let before = signIns
        harness.paizo.http.on(signIn, text: "", status: 503)
        _ = await harness.makeSyncedStore()
        #expect(signIns > before)
        #expect(storedRefusal == nil)
    }

    @Test func aLateRefusalOfTheOldPasswordDoesNotCountForTheNewOne() async throws {
        refusePassword()
        let client = InterruptedSignInHTTPClient(inner: harness.paizo.http)
        let password = harness.environment.paizoPassword
        let session = PaizoSession(http: client, password: password)
        client.duringFirstSignIn { [harness] in
            await MainActor.run { harness.paizo.installSignedInStore() }
            try? await password.keep(FakePaizo.account)
            try? await session.signIn(with: FakePaizo.account)
        }

        _ = try? await session.customerToken()

        #expect(storedRefusal == nil)
    }

    /// What an update can find under the key: nothing (2.2.0 and earlier store no refusal), the plain `true` of
    /// 2.3.0's build 484, and the date that `KeptPassword` stores for a Keychain item that has one.
    enum StoredRefusal: CaseIterable {
        case nothing, plainTrue, date

        var value: Any? {
            switch self {
            case .nothing: nil
            case .plainTrue: true
            case .date: Date(timeIntervalSince1970: 1_800_000_000)
            }
        }

        /// How often three launches after the update send the password that Paizo refuses.
        var expectedSignIns: Int { self == .nothing ? 1 : 0 }
    }

    @Test(arguments: StoredRefusal.allCases)
    func afterAnUpdateARefusedPasswordIsNotSentAgain(stored: StoredRefusal) async {
        refusePassword()
        harness.settingsStorage.set(stored.value, forKey: "paizoRefusedSignIn")

        for _ in 1...3 {
            let store = await harness.makeSyncedStore()
            #expect(store.visibleSyncs.map(\.progress.failure) == [refusal])
        }

        #expect(signIns == stored.expectedSignIns)
    }

    /// Nil when nothing is stored; our Keychain item has no date, so a refusal is a plain `true`.
    private var storedRefusal: Bool? { harness.settingsStorage.object(forKey: "paizoRefusedSignIn") as? Bool }

    private let refusal = PaizoError.keptPasswordRefused.localizedDescription

    private var signIns: Int { harness.paizo.http.count(of: "check_login") }

    /// The password was changed on the website: no store session, and the kept password is refused.
    private func refusePassword() {
        harness.paizo.http.on("GET https://store.paizo.com/customer/current.jwt", text: "<html></html>")
        harness.paizo.http.on("POST https://store.paizo.com/login.php?action=check_login") { _ in
            HTTPResponse(data: Data(), finalURL: URL(string: "https://store.paizo.com/login.php"))
        }
    }

    /// Paizo takes the password again. The store session is signed in only after a sign-in from now on.
    private func acceptPassword() {
        harness.paizo.installSignIn()
        let http = harness.paizo.http
        let before = signIns
        http.on("GET https://store.paizo.com/customer/current.jwt") { request in
            let isSignedIn = http.count(of: "check_login") > before
            return HTTPResponse(data: Data((isSignedIn ? FakePaizo.token : "<html></html>").utf8),
                                finalURL: request.url)
        }
    }

    /// A complete library with every title downloaded, last checked long ago.
    private func downloadEverything() async throws {
        let store = await harness.makeSyncedStore()
        for item in store.items {
            store.download(store.locator.target(for: item.editions[0], in: item))
        }
        await store.waitForDownloads()
        #expect(store.downloadedItemIDs.count == 2)
        #expect(signIns == 0)
        harness.clock.advance(by: 60 * UpdateCheckPolicy.day)
    }
}

/// Answers like `inner`, but runs `work` while the first sign-in's answer is on its way.
private final class InterruptedSignInHTTPClient: HTTPClient, @unchecked Sendable {
    private let inner: StubHTTPClient
    private let lock = NSLock()
    private var work: (@Sendable () async -> Void)?

    init(inner: StubHTTPClient) {
        self.inner = inner
    }

    func duringFirstSignIn(_ work: @escaping @Sendable () async -> Void) {
        lock.withLock { self.work = work }
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let response = try await inner.send(request)
        if request.httpMethod == "POST", let work = takeWork() {
            await work()
        }
        return response
    }

    func download(_ request: URLRequest, to destination: URL, progress: @escaping ProgressHandler) async throws {
        try await inner.download(request, to: destination, progress: progress)
    }

    private func takeWork() -> (@Sendable () async -> Void)? {
        lock.withLock {
            defer { work = nil }
            return work
        }
    }
}
