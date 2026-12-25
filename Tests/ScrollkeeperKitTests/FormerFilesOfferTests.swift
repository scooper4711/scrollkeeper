import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideAccounts
import Testing

/// The offer to remove what an earlier Paizo account downloaded (#185): never without asking, and never anything else.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct FormerFilesOfferTests {
    private let harness = StoreHarness()
    private let paizo: TwoCustomerPaizo
    private var data: URL { harness.environment.dataDirectory }

    init() {
        paizo = TwoCustomerPaizo(http: harness.paizo.http)
    }

    @Test func anotherAccountIsOfferedWhatTheFirstOneLeftAndNothingIsDeleted() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("PZO1E", in: store)
        #expect(store.formerFiles.isEmpty && !store.tellsOfFormerFiles)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.formerFiles.map(\.path) == [harness.path(of: file, in: store)])
        #expect(store.tellsOfFormerFiles)
        #expect(FileManager.default.fileExists(atPath: file.path) && harness.trash.contents.isEmpty)
    }

    @Test func removingTakesWhatIsOfferedAndLeavesAFileOfTheUsers() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("PZO1E", in: store)
        let own = file.deletingLastPathComponent().appending(path: "Notes.txt")
        try Data("mine".utf8).write(to: own)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        let present = try await harness.download("PZO2E", in: store)

        try await store.removeFormerFiles()

        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(harness.trash.contents.count == 1)
        #expect([own, present].allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        #expect(store.formerFiles.isEmpty)
    }

    @Test func anAccountThatLeftNothingIsNotTalkedAbout() async throws {
        let store = await harness.makeSyncedStore()
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        #expect(store.item(id: "PZO2E") != nil && !store.tellsOfFormerFiles)
    }

    @Test func whatCanNotGoToTheTrashStaysAndIsStillOffered() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("PZO1E", in: store)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        harness.trash.isMissing = true

        await #expect(throws: SignInFailure(message: LibraryOwners.filesNotRemoved)) {
            try await store.removeFormerFiles()
        }

        #expect(FileManager.default.fileExists(atPath: file.path) && store.formerFiles.count == 1)
    }

    @Test func theNoticeStaysClosedAfterARelaunchAndTheOfferStays() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("PZO1E", in: store)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        #expect(harness.makeStore().tellsOfFormerFiles)

        store.tellsOfFormerFiles = false

        let relaunched = await harness.makeSyncedStore()
        #expect(!relaunched.tellsOfFormerFiles && relaunched.formerFiles.count == 1)
    }

    /// The second account left nothing and kept what it read about; the third hasn't read of it.
    @Test func aThirdAccountIsToldOfTheFirstOnesFiles() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("PZO1E", in: store)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        store.tellsOfFormerFiles = false

        try await store.prepareChange(of: .paizo, to: "third@example.com")

        #expect(store.tellsOfFormerFiles)
    }

    @Test func nothingIsOfferedWhileSignedOutOrToTheAccountThatLeftIt() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("PZO1E", in: store)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        try await store.signOut()
        #expect(store.formerFiles.isEmpty)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.first)
        await store.waitUntilIdle()
        #expect(store.formerFiles.isEmpty && FileManager.default.fileExists(atPath: file.path))
        #expect(store.downloadedItemIDs == ["PZO1E"])
    }

    @Test func nothingIsOfferedBeforeTheNewListIsComplete() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("PZO1E", in: store)
        paizo.http.on("https://app.paizo.com/customer-library") { _ in throw URLError(.notConnectedToInternet) }

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        // As the next launch does, before it lists anything.
        await store.refreshFormerFiles()

        #expect(store.formerFiles.isEmpty)
    }

    @Test func anAccountTheKeychainRefusesLeavesNothingOnOffer() async throws {
        _ = try await harness.download("PZO1E", in: harness.makeSyncedStore())
        var environment = harness.environment
        environment.passwords[.paizo] = .forgetful(ReadOnlyCredentialStore(kept: TwoCustomerPaizo.first))
        let store = LibraryStore(environment: environment)
        await store.start()

        await #expect(throws: SignInFailure.self) {
            try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        }
        await store.refreshFormerFiles()

        #expect(FileManager.default.fileExists(atPath: data.appending(path: FormerDownloads.fileName).path))
        #expect(store.item(id: "PZO1E") != nil && store.formerFiles.isEmpty)
    }

    @Test func downloadsThatCanNotBeNotedRefuseTheOtherAccount() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("PZO1E", in: store)
        try FileManager.default.createDirectory(
            at: data.appending(path: FormerDownloads.fileName).appending(path: "in the way"),
            withIntermediateDirectories: true
        )

        await #expect(throws: SignInFailure.self) {
            try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        }

        #expect(store.account == .signedIn(email: TwoCustomerPaizo.first.email))
        #expect(harness.credentials.load() == TwoCustomerPaizo.first && store.item(id: "PZO1E") != nil)
    }

    @Test func aChangeCutOffAfterTheAccountWasKeptStillOffersTheFiles() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("PZO1E", in: store)
        try await store.prepareChange(of: .paizo, to: TwoCustomerPaizo.second.email)
        try harness.credentials.save(TwoCustomerPaizo.second)

        let relaunched = await harness.makeSyncedStore()

        #expect(relaunched.items.map(\.id) == ["PZO2E"])
        #expect(relaunched.formerFiles.map(\.path) == [harness.path(of: file, in: relaunched)])
    }

    /// The file lands on the disk after the first account's downloads were noted.
    @Test func aDownloadThatEndsDuringTheChangeIsOfferedToo() async throws {
        let store = await harness.makeSyncedStore()
        try await store.prepareChange(of: .paizo, to: TwoCustomerPaizo.second.email)
        let file = try await harness.download("PZO1E", in: store)
        try harness.credentials.save(TwoCustomerPaizo.second)
        store.accounts[.paizo] = .signedIn(email: TwoCustomerPaizo.second.email)

        await store.replaceList(of: .paizo)
        store.startFullSync()
        await store.waitUntilIdle()

        #expect(store.formerFiles.map(\.path) == [harness.path(of: file, in: store)])
    }

    @Test func aFreeTitlesFileIsNobodysToLeaveBehind() async throws {
        harness.builtInTitles = BuiltInTitles.all
        let store = await harness.makeSyncedStore()
        let free = try #require(store.targets { $0.packageID.hasPrefix(BuiltInTitles.packagePrefix) }.first)
        try harness.place("free", at: free.localURL)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.formerFiles.isEmpty && FileManager.default.fileExists(atPath: free.localURL.path))
        #expect(!FileManager.default.fileExists(atPath: data.appending(path: FormerDownloads.fileName).path))
    }
}

extension StoreHarness {
    /// Downloads the title's first edition and gives its place on the disk.
    func download(_ id: String, in store: LibraryStore) async throws -> URL {
        let item = try #require(store.item(id: id))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.download(target)
        await store.waitForDownloads()
        #expect(store.isDownloaded(target))
        return target.localURL
    }

    func place(_ text: String, at file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func path(of file: URL, in store: LibraryStore) -> String {
        String(file.standardizedFileURL.path.dropFirst(store.downloadDirectory.standardizedFileURL.path.count + 1))
    }
}
