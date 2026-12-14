import Foundation
@testable import ScrollkeeperKit
import Testing

@Suite struct MyMiniFactoryProviderTests {
    private let directory = TemporaryDirectory()

    private var provider: MyMiniFactoryProvider { MyMiniFactoryProvider(directory: directory.url) }

    private func download(_ name: String, objectID: String = "100001") -> MyMiniFactoryDownload {
        MyMiniFactoryMappingTests.download(name, objectID: objectID)
    }

    @Test func listsWhatWasDownloaded() async throws {
        try await provider.records.add(download("Sample Adventure Pack 1.zip"))
        try await provider.records.add(download("PZO12001 Pathfinder Player Core.zip", objectID: "100002"))
        let pages = PageCollector()

        try await provider.fetchAll(pagesAtOnce: 6) { await pages.add($0) }

        let page = try #require(await pages.all.first)
        #expect(page.entitlements.map(\.packageID) == ["mmf-100001-200001", "mmf-100002-200001"])
        #expect(page.fetchedCount == 2 && page.totalCount == 2 && page.pageNumber == 1)
    }

    @Test func aNewDownloadOfTheSameArchiveReplacesTheOld() async throws {
        try await provider.records.add(download("Sample Adventure Pack 1.zip"))
        try await provider.records.add(download("Sample Adventure Pack 1 v2.zip"))

        #expect(await provider.records.all().map(\.fileName) == ["Sample Adventure Pack 1 v2.zip"])
    }

    @Test func anUnreadableFileListsNothing() async throws {
        let file = directory.url.appending(path: MyMiniFactoryRecords.fileName)
        try Data("not json".utf8).write(to: file)
        let pages = PageCollector()

        try await provider.fetchNew(knownIDs: []) { await pages.add($0) }

        #expect(await pages.all.first?.entitlements.isEmpty == true)
    }

    @Test func describesOnlyItsOwnKeys() async throws {
        try await provider.records.add(download("Sample Adventure Pack 1.zip"))
        try await provider.records.add(download("PZO12001 Pathfinder Player Core.zip", objectID: "100002"))

        let metadata = await provider.productMetadata(forKeys: ["mmf-100001", "PZO12001E", "dtrpg-1"])

        #expect(metadata.map(\.sku) == ["mmf-100001"])
        #expect(await provider.productMetadata(forKeys: ["PZO12001E"]).isEmpty)
    }

    @Test func neverDownloadsByItself() async {
        let file = RemoteFile(entitlement: MyMiniFactoryMapping.entitlement(for: download("Sample Pack.zip")))
        await #expect(throws: MyMiniFactoryError.downloadsInBrowser(name: "Sample Pack")) {
            try await provider.downloadURL(for: file)
        }
        await #expect(throws: SourceUnavailableError.self) {
            try await provider.fetchFileStatus(packageID: "mmf-100001-200001")
        }
        #expect(provider.maximumConcurrentDownloads == 1 && !provider.supportsFileStatusLookups)
    }

    @Test func signingInChecksNothingAndForgettingDropsTheDownloads() async throws {
        try await provider.signIn(with: .browserSignIn)
        try await provider.records.add(download("Sample Adventure Pack 1.zip"))

        await provider.forgetLibrary()

        #expect(await provider.records.all().isEmpty)
        #expect(Credentials.browserSignIn.isComplete)
    }

    @Test func errorsSayWhatFailedAndWhy() {
        let expected = "Keeping Minis.zip failed: it holds no PDF, and Scrollkeeper keeps only the PDFs of "
            + "MyMiniFactory downloads."
        #expect(MyMiniFactoryError.noPDFs(name: "Minis.zip").localizedDescription == expected)
        #expect(MyMiniFactoryError.notListed(name: "Pack.zip").localizedDescription
            == "Keeping Pack.zip failed: Scrollkeeper couldn't add it to the library.")
    }
}

/// Collects the pages a sync hands over.
private actor PageCollector {
    private(set) var all: [SyncPage] = []

    func add(_ page: SyncPage) { all.append(page) }
}
