import Foundation
@testable import ScrollkeeperKit
import Testing

@MainActor
@Suite struct MyMiniFactoryStoreTests {
    private let harness = StoreHarness(records: StoreHarness.records + [
        Fixtures.record(id: "core", name: "Pathfinder Player Core", sku: "PZO12001E")
    ])
    private let downloads = TemporaryDirectory()

    /// A file as the browser leaves it: a zip of the given files, or a PDF.
    private func downloaded(_ name: String, files: [String: String] = [:]) throws -> URL {
        let url = downloads.url.appending(path: name)
        let data = files.isEmpty ? Data("%PDF-fake".utf8) : try Fixtures.zipArchive(files: files)
        try data.write(to: url)
        return url
    }

    private static let pack = ["Pack/Adventure.pdf": "%PDF-a", "Pack/Maps.pdf": "%PDF-m", "Pack/Mini.stl": "solid"]

    @Test func keepsThePDFsOfADownloadAsAMyMiniFactoryTitle() async throws {
        let store = await harness.makeSyncedStore()
        let file = try downloaded("Sample Adventure Pack 1.zip", files: Self.pack)

        let filing = try await store.fileMyMiniFactoryDownload(
            file, from: MyMiniFactoryMappingTests.packAddress, named: "Sample Adventure Pack 1.zip"
        )

        #expect(filing == MyMiniFactoryFiling(title: "Sample Adventure Pack 1", pdfCount: 2))
        #expect(store.account(for: .myMiniFactory) == .signedIn(email: Credentials.browserAccount))
        let item = try #require(store.item(id: "mmf-100001"))
        let target = store.locator.target(for: item.editions[0], in: item)
        #expect(store.files(in: target).map(\.lastPathComponent) == ["Adventure.pdf", "Maps.pdf"])
        #expect(target.localURL.lastPathComponent == "Sample Adventure Pack 1 (MyMiniFactory)")
        #expect(store.downloadedItemIDs.contains("mmf-100001"))
        #expect(!FileManager.default.fileExists(atPath: file.path))
        await store.waitUntilIdle()
        #expect(store.item(id: "mmf-100001")?.metadata.name == "Sample Adventure Pack 1")
    }

    @Test func aPaizoBookJoinsItsPaizoTitle() async throws {
        let store = await harness.makeSyncedStore()
        let file = try downloaded("PZO12001 Pathfinder Player Core.zip", files: ["Core.pdf": "%PDF"])

        try await store.fileMyMiniFactoryDownload(
            file, from: MyMiniFactoryMappingTests.packAddress, named: "PZO12001 Pathfinder Player Core.zip"
        )

        let item = try #require(store.item(id: "PZO12001E"))
        #expect(Set(item.editions.map(\.entitlement.source)) == [.paizo, .myMiniFactory])
    }

    @Test func aPDFIsKeptAsItIs() async throws {
        let store = await harness.makeSyncedStore()
        let file = try downloaded("Sample Dragon PDF.pdf")

        let filing = try await store.fileMyMiniFactoryDownload(file, from: nil, named: "Sample Dragon PDF.pdf")

        #expect(filing.pdfCount == 1)
        let item = try #require(store.item(id: "mmf-file-sample-dragon-pdf"))
        let target = store.locator.target(for: item.editions[0], in: item)
        #expect(try String(contentsOf: target.localURL, encoding: .utf8) == "%PDF-fake")
    }

    @Test func aDownloadWithoutPDFsIsNotKept() async throws {
        let store = await harness.makeSyncedStore()
        let file = try downloaded("Miniatures.zip", files: ["Mini.stl": "solid"])

        await #expect(throws: MyMiniFactoryError.noPDFs(name: "Miniatures.zip")) {
            try await store.fileMyMiniFactoryDownload(file, from: nil, named: "Miniatures.zip")
        }

        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(store.account(for: .myMiniFactory) == .signedOut)
        #expect(!store.items.contains { $0.editions.contains { $0.entitlement.source == .myMiniFactory } })
    }

    @Test func theDownloadsAreTheLibraryAtTheNextLaunch() async throws {
        let store = await harness.makeSyncedStore()
        let file = try downloaded("Sample Adventure Pack 1.zip", files: Self.pack)
        try await store.fileMyMiniFactoryDownload(
            file, from: MyMiniFactoryMappingTests.packAddress, named: "Sample Adventure Pack 1.zip"
        )
        await store.waitUntilIdle()
        harness.otherCredentials[.myMiniFactory] = MemoryCredentialStore(.browserSignIn)

        let relaunched = await harness.makeSyncedStore()

        #expect(relaunched.item(id: "mmf-100001") != nil)
        #expect(relaunched.downloadedItemIDs.contains("mmf-100001"))
    }

    @Test func aMyMiniFactoryEditionIsDownloadedInTheBrowserOnly() async throws {
        let store = await harness.makeSyncedStore()
        let file = try downloaded("Sample Adventure Pack 1.zip", files: Self.pack)
        try await store.fileMyMiniFactoryDownload(
            file, from: MyMiniFactoryMappingTests.packAddress, named: "Sample Adventure Pack 1.zip"
        )
        let item = try #require(store.item(id: "mmf-100001"))
        let target = store.locator.target(for: item.editions[0], in: item)
        store.deleteDownload(target)

        store.download(target)
        await store.waitForDownloads()

        let message = MyMiniFactoryError.downloadsInBrowser(name: "Sample Adventure Pack 1").localizedDescription
        #expect(store.downloads[target.id] == .failed(message))
    }

    @Test func removingMyMiniFactoryForgetsItsTitlesButKeepsTheFiles() async throws {
        let store = await harness.makeSyncedStore()
        await store.addMyMiniFactory()
        let file = try downloaded("Sample Adventure Pack 1.zip", files: Self.pack)
        try await store.fileMyMiniFactoryDownload(
            file, from: MyMiniFactoryMappingTests.packAddress, named: "Sample Adventure Pack 1.zip"
        )
        let item = try #require(store.item(id: "mmf-100001"))
        let target = store.locator.target(for: item.editions[0], in: item)

        await store.signOut(from: .myMiniFactory)

        #expect(store.account(for: .myMiniFactory) == .signedOut)
        #expect(store.item(id: "mmf-100001") == nil)
        #expect(store.item(id: "PZO1E") != nil)
        #expect(FileManager.default.fileExists(atPath: target.localURL.path))
        let records = MyMiniFactoryRecords(directory: harness.environment.dataDirectory)
        #expect(try await records.all().isEmpty)
    }

    @Test func anUnreadableListKeepsTheTitlesAndTheFile() async throws {
        let store = await harness.makeSyncedStore()
        let file = try downloaded("Sample Adventure Pack 1.zip", files: Self.pack)
        try await store.fileMyMiniFactoryDownload(
            file, from: MyMiniFactoryMappingTests.packAddress, named: "Sample Adventure Pack 1.zip"
        )
        await store.waitUntilIdle()
        let list = harness.environment.dataDirectory.appending(path: MyMiniFactoryRecords.fileName)
        try Data("not json".utf8).write(to: list)

        store.startFullSync(of: .myMiniFactory)
        await store.waitUntilIdle()

        #expect(store.item(id: "mmf-100001") != nil)
        #expect(store.syncs[.myMiniFactory]?.failure == MyMiniFactoryError.recordsUnreadable.localizedDescription)
        let another = try downloaded("Sample Adventure Pack 2.zip", files: Self.pack)
        await #expect(throws: MyMiniFactoryError.recordsUnreadable) {
            try await store.fileMyMiniFactoryDownload(another, from: nil, named: "Sample Adventure Pack 2.zip")
        }
        #expect(try String(contentsOf: list, encoding: .utf8) == "not json")
    }

    @Test func aStoreWithoutMyMiniFactoryKeepsNothing() async throws {
        let environment = harness.environment
        let store = LibraryStore(environment: environment, providers: [:])
        let file = try downloaded("Sample Dragon PDF.pdf")

        let refusal = SourceUnavailableError(operation: "Keeping Sample Dragon PDF.pdf", store: "MyMiniFactory")
        await #expect(throws: refusal) {
            try await store.fileMyMiniFactoryDownload(file, from: nil, named: "Sample Dragon PDF.pdf")
        }
        #expect(store.items.isEmpty)
    }
}

@MainActor
@Suite struct MyMiniFactoryDemoTests {
    @Test func theDemoLibraryKeepsNoMyMiniFactoryDownload() async throws {
        let store = LibraryStore(environment: .demo(outside: StubHTTPClient()))
        let folder = TemporaryDirectory()
        let file = folder.url.appending(path: "Sample Dragon PDF.pdf")
        try Data("%PDF".utf8).write(to: file)

        await #expect(throws: MyMiniFactoryError.notInDemo) {
            try await store.fileMyMiniFactoryDownload(file, from: nil, named: "Sample Dragon PDF.pdf")
        }

        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(store.account(for: .myMiniFactory) == .signedOut)
        store.endDemo()
    }
}
