import Foundation
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// A DriveThruRPG key that was refused is not sent again by itself (#190), and only a refusal counts as one.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct RefusedKeyTests {
    private let harness = StoreHarness(account: nil)
    private let credentials = MemoryCredentialStore(.applicationKey(FakeDriveThru.key))
    private let fake: FakeDriveThru

    init() {
        fake = FakeDriveThru(http: harness.paizo.http)
        harness.otherCredentials[.driveThruRPG] = credentials
        fake.installSignIn()
        fake.installLibrary([
            FakeDriveThru.item(orderProductID: "9001", productID: "370048", name: "The Sunken Vault"),
            FakeDriveThru.item(orderProductID: "9002", productID: "370049", name: "The Drowned Tower")
        ])
        fake.installProducts([:])
        fake.installDownload(orderProductID: "9001", preparingChecks: 0)
    }

    // MARK: Refused

    @Test func threeLaunchesWithAnIncompleteListSendItOnce() async {
        answer(with: 496)

        for _ in 1...3 {
            let store = await harness.makeSyncedStore()
            #expect(store.visibleSyncs.map(\.progress.failure) == [refusal])
            #expect(store.visibleSyncs.map(\.progress.leadsToAccounts) == [true])
        }

        #expect(keysSent == 1)
    }

    @Test func buttonsAndDownloadsDoNotSendItAgainAndDownloadedBooksStay() async throws {
        let book = try await downloadABook()
        answer(with: 496)
        let before = keysSent
        let store = await harness.makeSyncedStore()

        for _ in 1...3 {
            store.startRefresh()
            await store.waitUntilIdle()
            store.startFullSync()
            await store.waitUntilIdle()
        }
        let other = try #require(store.item(id: "dtrpg-370049"))
        let target = store.locator.target(for: other.editions[0], in: other)
        store.download(target)
        await store.waitForDownloads()

        #expect(keysSent == before + 1)
        #expect(store.downloads[target.id] == .failed(refusal))
        #expect(store.downloadedItemIDs == ["dtrpg-370048"])
        #expect(FileManager.default.fileExists(atPath: book.path))
    }

    @Test func aLaunchWithACompleteListSaysSoWithoutSendingIt() async throws {
        _ = try await downloadABook()
        answer(with: 496)
        let store = await harness.makeSyncedStore()
        store.startRefresh()
        await store.waitUntilIdle()
        let before = keysSent

        let relaunched = await harness.makeSyncedStore()

        #expect(relaunched.visibleSyncs.map(\.progress.failure) == [refusal])
        #expect(relaunched.items.count == 2 && keysSent == before)
    }

    @Test func aNewKeyEndsIt() async throws {
        try credentials.save(.applicationKey("OLD-KEY"))
        let store = await harness.makeSyncedStore()
        #expect(storedRefusal == true)

        try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeDriveThru.key))
        await store.waitUntilIdle()

        #expect(storedRefusal == nil)
        #expect(store.visibleSyncs.isEmpty && store.items.count == 2)
        #expect(await harness.makeSyncedStore().visibleSyncs.isEmpty)
    }

    @Test func aWrongKeyInTheFormLeavesTheKeptOneRefused() async {
        answer(with: 496)
        let store = await harness.makeSyncedStore()

        await #expect(throws: SignInFailure(DriveThruError.signInRejected)) {
            try await store.signIn(to: .driveThruRPG, with: .applicationKey("WRONG"))
        }
        _ = await harness.makeSyncedStore()

        #expect(keysSent == 2 && storedRefusal == true)
    }

    @Test func signingOutForgetsIt() async throws {
        answer(with: 496)
        let store = await harness.makeSyncedStore()
        #expect(storedRefusal == true)

        try await store.signOut(from: .driveThruRPG)

        #expect(storedRefusal == nil)
    }

    @Test func aLateRefusalOfTheOldKeyDoesNotCountForTheNewOne() async throws {
        try credentials.save(.applicationKey("OLD-KEY"))
        let client = InterruptedSignInHTTPClient(inner: harness.paizo.http)
        let password = harness.environment.password(of: .driveThruRPG)
        let session = DriveThruSession(http: client, password: password)
        client.duringFirstSignIn { try? await password.keep(.applicationKey(FakeDriveThru.key)) }

        let token = try await session.token()

        #expect(!token.isEmpty && storedRefusal == nil && keysSent == 2)
    }

    /// The old account's token names its customer, and would list the old account's library.
    @Test func aLateTokenOfTheOldKeyIsNotUsedForTheNewOne() async throws {
        let new = FakeDriveThru.validToken(label: "new")
        fake.installSignIn(tokens: [FakeDriveThru.validToken(label: "old"), new])
        let client = InterruptedSignInHTTPClient(inner: harness.paizo.http)
        let password = harness.environment.password(of: .driveThruRPG)
        let session = DriveThruSession(http: client, password: password)
        client.duringFirstSignIn { try? await password.keep(.applicationKey(FakeDriveThru.key)) }

        #expect(try await session.token() == new)
    }

    // MARK: Not refused

    /// What DriveThruRPG, or something on the way there, may answer to a good key.
    enum UnclearAnswer: CaseIterable {
        case unauthorized, blocked, tooManyRequests, serverFault, timeout

        var status: Int? {
            switch self {
            case .unauthorized: 401
            case .blocked: 403
            case .tooManyRequests: 429
            case .serverFault: 500
            case .timeout: nil
            }
        }
    }

    @Test(arguments: UnclearAnswer.allCases)
    func anythingElseLocksOutNoGoodKey(unclear: UnclearAnswer) async {
        answer(with: unclear.status)
        for launch in 1...3 {
            let store = await harness.makeSyncedStore()
            #expect(store.visibleSyncs.first?.progress.failure.isEmpty == false)
            #expect(storedRefusal == nil && keysSent == 2 * launch)
        }

        fake.installSignIn()
        let store = await harness.makeSyncedStore()

        #expect(store.visibleSyncs.isEmpty && store.items.count == 2)
    }

    @Test func withoutAnAnswerItIsSentTwiceAndThenOncePerRequestOfTheUser() async {
        answer(with: 401)
        let store = await harness.makeSyncedStore()
        #expect(store.syncs[.driveThruRPG]?.failure == DriveThruError.signInRejected.localizedDescription)
        #expect(store.syncs[.driveThruRPG]?.leadsToAccounts == true)

        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()
        #expect(keysSent == 2)
        #expect(store.syncs[.driveThruRPG]?.failure == DriveThruError.signInUnanswered.localizedDescription)
        #expect(store.syncs[.driveThruRPG]?.leadsToAccounts == true)

        store.startFullSync()
        await store.waitUntilIdle()
        #expect(keysSent == 3)
    }

    /// A failure that doesn't say which address failed uses up what may be sent without an answer (`UnsentKeyTests` has
    /// the ones that do), so one request of the user's has to be enough.
    @Test func afterALaunchWithAnUnclearFailureOneRefreshIsEnough() async {
        answer { throw URLError(.notConnectedToInternet) }
        let store = await harness.makeSyncedStore()
        let offline = FailureMessage.text(for: URLError(.notConnectedToInternet))
        #expect(store.syncs[.driveThruRPG]?.failure == offline)
        #expect(store.syncs[.driveThruRPG]?.leadsToAccounts == false)
        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()

        fake.installSignIn()
        store.startFullSync(of: .driveThruRPG)
        await store.waitUntilIdle()
        #expect(store.syncs[.driveThruRPG]?.failure == "Scrollkeeper couldn't sign in to DriveThruRPG. Try again. "
            + "If it keeps failing, enter a new application key under Accounts.")

        store.startRefresh()
        await store.waitUntilIdle()
        #expect(store.visibleSyncs.isEmpty && store.items.count == 2)
        #expect(storedRefusal == nil)
    }

    @Test func aTimeoutNamesTheStoreThatDidNotAnswer() async {
        answer(with: nil)
        let store = await harness.makeSyncedStore()
        #expect(store.syncs[.driveThruRPG]?.failure.hasPrefix("DriveThruRPG's website did not answer.") == true)

        await #expect(throws: SignInFailure(URLError(.timedOut), from: .driveThruRPG)) {
            try await store.signIn(to: .driveThruRPG, with: .applicationKey(FakeDriveThru.key))
        }
    }

    @Test func aServerFaultLeadsNobodyToTheAccounts() async {
        answer(with: 500)
        let store = await harness.makeSyncedStore()
        #expect(store.syncs[.driveThruRPG]?.leadsToAccounts == false)
    }

    // MARK: Helpers

    /// Nil when nothing is stored; our Keychain item has no date, so a refusal is a plain `true`.
    private var storedRefusal: Bool? { harness.settingsStorage.object(forKey: "driveThruRPGRefusedSignIn") as? Bool }

    private let refusal = DriveThruError.keptKeyRefused.localizedDescription

    private var keysSent: Int { harness.paizo.http.count(of: "auth_key") }

    /// Every key is answered with `status` from now on; nil lets the request time out.
    private func answer(with status: Int?) {
        answer {
            guard let status else { throw URLError(.timedOut) }
            return status
        }
    }

    private func answer(_ status: @escaping @Sendable () throws -> Int) {
        harness.paizo.http.on("POST \(FakeDriveThru.api)auth_key") { request in
            HTTPResponse(data: Data(), statusCode: try status(), finalURL: request.url)
        }
    }

    /// A complete library with one title downloaded.
    private func downloadABook() async throws -> URL {
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "dtrpg-370048"))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.download(target)
        await store.waitForDownloads()
        #expect(store.downloadedItemIDs == ["dtrpg-370048"])
        return target.localURL
    }
}
