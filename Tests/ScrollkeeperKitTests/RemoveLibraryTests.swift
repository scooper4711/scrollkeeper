import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideAccounts
import TablesideShared
import Testing

/// Remove Library from This Device (#185): what goes, and that the rest goes only when it was chosen.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct RemoveLibraryTests {
    private let harness = StoreHarness()
    private let paizo: TwoCustomerPaizo
    private let provider = FakeProvider(library: [FakeProvider.entitlement("Third Party Book", sku: "DT1")])
    private var data: URL { harness.environment.dataDirectory }

    init() {
        paizo = TwoCustomerPaizo(http: harness.paizo.http)
        harness.otherProviders[.driveThruRPG] = provider
        harness.paizo.http.on(FakeProvider.downloadHost, text: "%PDF-other")
        harness.otherCredentials[.driveThruRPG] = MemoryCredentialStore(.applicationKey(FakeProvider.acceptedKey))
    }

    @Test func theAccountsTheListAndTheCoversGoAndTheRestStays() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("PZO1E", in: store)
        store.addTag("Favorite", to: "PZO1E")
        store.setProductLine(.fiction, for: "PZO1E")

        try await store.removeLibrary(AlsoRemoved())

        #expect(store.items.isEmpty && !store.hasAnyAccount)
        #expect(harness.credentials.load() == nil && harness.otherCredentials[.driveThruRPG]?.load() == nil)
        #expect(provider.keptWhenForgetting == [[]])
        #expect(files() == ["choices.json", FormerDownloads.fileName, "userdata.json"])
        #expect(store.covers.storedFileNames().isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path) && harness.trash.contents.isEmpty)

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.first)
        await store.waitUntilIdle()
        #expect(store.item(id: "PZO1E")?.tags == ["Favorite"])
        #expect(store.downloadedItemIDs == ["PZO1E"] && store.formerFiles.isEmpty)
    }

    @Test func whatStaysIsOfferedToAnotherAccountAndNamesNobody() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("PZO1E", in: store)
        try await store.removeLibrary(AlsoRemoved())
        let noted = try String(contentsOf: data.appending(path: FormerDownloads.fileName), encoding: .utf8)
        #expect(!noted.contains(LibraryOwners.owner(email: TwoCustomerPaizo.first.email)))

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()

        #expect(store.formerFiles.count == 1)
    }

    @Test func anEarlierAccountsMarkGoesToo() async throws {
        let store = await harness.makeSyncedStore()
        _ = try await harness.download("PZO1E", in: store)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        let first = LibraryOwners.owner(email: TwoCustomerPaizo.first.email)
        let noted = data.appending(path: FormerDownloads.fileName)
        #expect(try String(contentsOf: noted, encoding: .utf8).contains(first))

        try await store.removeLibrary(AlsoRemoved())

        #expect(try !String(contentsOf: noted, encoding: .utf8).contains(first))
    }

    @Test func tagsAndChoicesGoWhenChosenAlsoThoseThatCouldNotBeRead() async throws {
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: data.appending(path: "userdata.json"))
        let store = await harness.makeSyncedStore()
        await store.startOver()
        store.addTag("Favorite", to: "PZO1E")
        store.setProductLine(.fiction, for: "PZO1E")
        await store.waitUntilIdle()
        #expect(files().contains("userdata-unreadable-1.json"))

        try await store.removeLibrary(AlsoRemoved(userData: true))

        #expect(files().isEmpty)
        let relaunched = await harness.makeSyncedStore()
        #expect(relaunched.snapshot.tags.isEmpty && relaunched.snapshot.choices.isEmpty)
    }

    @Test func downloadsGoWhenChosenAndAFileOfTheUsersStays() async throws {
        let store = await harness.makeSyncedStore()
        let paizos = try await harness.download("PZO1E", in: store)
        let other = try await harness.download("DT1", in: store)
        let own = paizos.deletingLastPathComponent().appending(path: "Notes.txt")
        let loose = store.downloadDirectory.appending(path: "Mine.pdf")
        let cutOff = other.appendingPathExtension("download")
        for file in [own, loose, cutOff] { try harness.place("own", at: file) }
        #expect(await store.allDownloads().count == 2)

        try await store.removeLibrary(AlsoRemoved(downloads: true))

        #expect(Set(store.downloadDirectory.textFiles().keys) == [harness.path(of: own, in: store), "Mine.pdf"])
        #expect(harness.trash.contents.count == 2 && !store.tellsOfFormerFiles)
        #expect(files().isEmpty)
    }

    @Test func anEarlierAccountsFilesAreAmongAllDownloads() async throws {
        let store = await harness.makeSyncedStore()
        let former = try await harness.download("PZO1E", in: store)
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        #expect(await store.allDownloads().map(\.path) == [harness.path(of: former, in: store)])

        try await store.removeLibrary(AlsoRemoved(downloads: true))

        #expect(!FileManager.default.fileExists(atPath: former.path))
    }

    @Test func aDownloadThatCanNotGoIsSaidAndCanBeAskedForAgain() async throws {
        let store = await harness.makeSyncedStore()
        let file = try await harness.download("PZO1E", in: store)
        harness.trash.isMissing = true

        await #expect(throws: SignInFailure(message: LibraryOwners.libraryNotRemoved)) {
            try await store.removeLibrary(AlsoRemoved(downloads: true))
        }
        #expect(store.items.isEmpty && FileManager.default.fileExists(atPath: file.path))
        #expect(await store.allDownloads().count == 1)

        harness.trash.isMissing = false
        try await store.removeLibrary(AlsoRemoved(downloads: true))
        #expect(!FileManager.default.fileExists(atPath: file.path) && files().isEmpty)
    }

    @Test func aKeychainThatKeepsTheAccountLosesNothing() async throws {
        _ = await harness.makeSyncedStore()
        var environment = harness.environment
        environment.passwords[.paizo] = .forgetful(ReadOnlyCredentialStore(kept: TwoCustomerPaizo.first))
        let store = LibraryStore(environment: environment)
        await store.start()

        await #expect(throws: (any Error).self) {
            try await store.removeLibrary(AlsoRemoved(userData: true, downloads: true))
        }

        #expect(store.item(id: "PZO1E") != nil && store.hasAnyAccount)
    }

    @Test func aDownloadUnderWayLeavesNothing() async throws {
        let store = await harness.makeSyncedStore()
        let item = try #require(store.item(id: "PZO1E"))
        store.download(store.locator.target(for: item.editions[0], in: item))

        try await store.removeLibrary(AlsoRemoved(downloads: true))
        await store.waitForDownloads()

        #expect(store.downloadDirectory.textFiles().isEmpty && store.downloadJobs.isEmpty)
    }

    /// Cut off just after the other account was kept; the next launch has no connection, so nothing new is listed.
    @Test(arguments: [true, false])
    func aChangeFinishedAtLaunchEmptiesTheOtherAppsLists(withFreeTitles: Bool) async throws {
        harness.usesToolkitFolder = true
        harness.builtInTitles = withFreeTitles ? BuiltInTitles.all : []
        harness.otherCredentials = [:]
        let store = await harness.makeSyncedStore()
        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        #expect(try listed().contains("PZO2E") && listedMaps().contains("PZO2E"))
        try await store.prepareChange(of: .paizo, to: TwoCustomerPaizo.first.email)
        try harness.credentials.save(TwoCustomerPaizo.first)
        harness.paizo.http.on("GET https://store.paizo.com/login.php") { _ in throw URLError(.notConnectedToInternet) }

        _ = await harness.makeSyncedStore()

        #expect(try !listed().contains("PZO2E") && !listedMaps().contains("PZO2E"))
    }

    /// A cut-off download is tried again when the app comes back to the front: not for a library that is gone.
    @Test(arguments: [true, false])
    func aDownloadThatWasCutOffIsNotTriedAgain(afterRemoving: Bool) async throws {
        harness.builtInTitles = BuiltInTitles.all
        let store = await harness.makeSyncedStore()
        let targets = store.targets { $0.source == .paizo }
        for file in ["https://s3.example/signed"] + targets.filter(\.remote.isPublic).map(\.remote.filePath) {
            harness.paizo.http.on(file) { _ in throw URLError(.networkConnectionLost) }
        }
        targets.forEach(store.download)
        await store.waitForDownloads()
        #expect(store.downloadJobs.map(\.state) == targets.map { _ in .interrupted })
        #expect(Set(targets.map(\.remote.isPublic)) == [true, false])

        if afterRemoving {
            try await store.removeLibrary(AlsoRemoved(downloads: true))
        } else {
            try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        }
        await store.waitUntilIdle()

        #expect(store.downloadJobs.isEmpty)
        store.resumeInterruptedDownloads()
        #expect(store.pendingDownloadCount == 0)
    }

    /// The lists the other Toolkit apps read, also for a library without the free titles.
    @Test(arguments: [true, false])
    func theOtherAppsListsNameNoRemovedTitle(withFreeTitles: Bool) async throws {
        harness.usesToolkitFolder = true
        harness.builtInTitles = withFreeTitles ? BuiltInTitles.all : []
        let store = await harness.makeSyncedStore()
        #expect(try listed().contains("PZO1E"))

        try await store.signIn(to: .paizo, with: TwoCustomerPaizo.second)
        await store.waitUntilIdle()
        #expect(try !listed().contains("PZO1E") && listed().contains("PZO2E"))

        try await store.removeLibrary(AlsoRemoved())
        await store.waitUntilIdle()
        #expect(try !listed().contains("PZO1E") && !listed().contains("PZO2E") && !listed().contains("DT1"))
        #expect(try !listedMaps().contains("PZO2E"))
    }

    private func listedMaps() throws -> String {
        try String(contentsOf: harness.environment.mapIndexURL, encoding: .utf8)
    }

    private func listed() throws -> [String] {
        guard case let .loaded(library) = ScrollkeeperLibrary.read(from: harness.toolkitFolder) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return library.titles.map(\.sku)
    }

    /// What is left in the data folder, without the downloads and the covers.
    private func files() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: data.path)) ?? []
        return names.filter { $0.hasSuffix(".json") }.sorted()
    }
}
