import Foundation
@testable import ScrollkeeperKit
import Testing

/// Stand-in items and archives: none of the numbers or names is a real purchase.
@Suite struct MyMiniFactoryMappingTests {
    static let packAddress = URL(string: "https://www.myminifactory.com/download/100001?archive_id=200001")

    static func download(_ fileName: String, objectID: String = "100001", archiveID: String = "200001",
                         pdfPaths: [String] = ["Pack/Adventure.pdf"]) -> MyMiniFactoryDownload {
        let link = objectID.isEmpty ? nil : MyMiniFactoryLink(objectID: objectID, archiveID: archiveID)
        return MyMiniFactoryDownload(
            link: link, fileName: fileName, pdfPaths: pdfPaths, dateAdded: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    @Test func readsADownloadAddressWithItsArchive() throws {
        let link = try #require(Self.packAddress.flatMap(MyMiniFactoryLink.init(url:)))
        #expect(link == MyMiniFactoryLink(objectID: "100001", archiveID: "200001"))
        #expect(link.address == "https://www.myminifactory.com/download/100001?archive_id=200001")
    }

    @Test func readsAnOlderItemsAddressWithoutAnArchive() throws {
        let url = try #require(URL(string: "https://myminifactory.com/download/100001"))
        let link = try #require(MyMiniFactoryLink(url: url))
        #expect(link.archiveID.isEmpty)
        #expect(link.address == "https://www.myminifactory.com/download/100001")
    }

    @Test(arguments: [
        "https://cdn.example.com/download/100001?archive_id=200001",
        "https://www.myminifactory.com/object/3d-print-100001",
        "https://www.myminifactory.com/download/abc",
        "https://www.myminifactory.com/download/100001/extra"
    ])
    func ignoresOtherAddresses(_ address: String) throws {
        #expect(MyMiniFactoryLink(url: try #require(URL(string: address))) == nil)
    }

    @Test func dropsAnArchiveNumberThatIsNotANumber() throws {
        let url = try #require(URL(string: "https://www.myminifactory.com/download/100001?archive_id=x1"))
        #expect(MyMiniFactoryLink(url: url)?.archiveID == "")
    }

    @Test(arguments: [
        ("PZO14502-E Sample Adventure Pack 2.zip", "PZO14502E", "Sample Adventure Pack 2"),
        ("PZO12001 Pathfinder Player Core.zip", "PZO12001E", "Pathfinder Player Core"),
        ("PZO12001E Pathfinder Player Core.zip", "PZO12001E", "Pathfinder Player Core"),
        ("Sample Dragon PDF.pdf", nil, "Sample Dragon"),
        ("Sample Adventure Pack 1.zip", nil, "Sample Adventure Pack 1"),
        ("PZO12001.zip", "PZO12001E", "PZO12001"),
        ("PZO9500-6E Sample Module.zip", nil, "PZO9500-6E Sample Module")
    ])
    func readsTheSKUAndNameFromTheFileName(_ fileName: String, sku: String?, name: String) {
        #expect(MyMiniFactoryMapping.paizoSKU(in: fileName) == sku)
        #expect(MyMiniFactoryMapping.displayName(fileName) == name)
    }

    @Test func anArchiveIsOneEntitlementOfItsItem() {
        let entitlement = MyMiniFactoryMapping.entitlement(for: Self.download("Sample Adventure Pack 1.zip"))

        #expect(entitlement.packageID == "mmf-100001-200001")
        #expect(entitlement.resolvedSKU == "mmf-100001")
        #expect(entitlement.displayName == "Sample Adventure Pack 1")
        #expect(entitlement.source == .myMiniFactory)
        #expect(entitlement.fileName == "Sample Adventure Pack 1.zip" && entitlement.isArchive)
        #expect(entitlement.filePath == "https://www.myminifactory.com/download/100001?archive_id=200001")
        #expect(entitlement.assetCount == 1)
        #expect(entitlement.dateGranted == Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func aPaizoBookIsFiledUnderItsSKU() {
        let entitlement = MyMiniFactoryMapping.entitlement(for: Self.download("PZO12001 Pathfinder Player Core.zip"))
        #expect(entitlement.resolvedSKU == "PZO12001E")
        #expect(entitlement.packageID == "mmf-100001-200001")
    }

    @Test func anOlderItemIsKnownByItsObjectAlone() {
        let download = Self.download("Sample Adventure Pack 1.zip", archiveID: "")
        #expect(MyMiniFactoryMapping.packageID(for: download) == "mmf-100001")
        #expect(MyMiniFactoryMapping.entitlement(for: download).filePath
            == "https://www.myminifactory.com/download/100001")
    }

    @Test func aDownloadWithoutAnAddressIsKnownByItsFileName() {
        let entitlement = MyMiniFactoryMapping.entitlement(for: Self.download("Sample Pack: 1.zip", objectID: ""))
        #expect(entitlement.packageID == "mmf-file-sample-pack-1")
        #expect(entitlement.resolvedSKU == "mmf-file-sample-pack-1")
        #expect(entitlement.filePath == MyMiniFactoryMapping.libraryAddress)
    }

    @Test func describesATitleOnlyMyMiniFactorySellsByItsName() {
        let metadata = MyMiniFactoryMapping.metadata(for: Self.download("Sample Adventure Pack 1.zip"))
        #expect(metadata.sku == "mmf-100001" && metadata.name == "Sample Adventure Pack 1")
    }

    @Test func myMiniFactoryKeysAreKnownOnlyToTheirStore() {
        #expect(LibrarySource.isStoreOnlyKey("mmf-100001"))
        #expect(LibrarySource.isStoreOnlyKey("dtrpg-1"))
        #expect(!LibrarySource.isStoreOnlyKey("PZO12001E"))
    }

    @Test func theSourceIsNamedAndFiled() {
        #expect(LibrarySource.myMiniFactory.label == "MyMiniFactory")
        #expect(LibrarySource.myMiniFactory.keychainServer == "www.myminifactory.com")
        #expect(LibrarySource.myMiniFactory.secretName == "sign-in")
    }
}

@Suite struct MyMiniFactoryFilingAddressTests {
    private let own = URL(string: "https://www.myminifactory.com/download/100001?archive_id=200001")
    private let remembered = URL(string: "https://www.myminifactory.com/download/100002?archive_id=200002")
    private let cdn = URL(string: "https://cdn.example.com/files/pack.zip")

    @Test func aDownloadsOwnAddressComesFirst() {
        #expect(MyMiniFactoryLink.filingAddress(own: own, remembered: remembered) == own)
    }

    @Test func aRedirectedDownloadIsFiledByTheAddressItWasAskedFor() {
        #expect(MyMiniFactoryLink.filingAddress(own: cdn, remembered: remembered) == remembered)
    }

    @Test func withoutEitherItIsKnownByItsName() {
        #expect(MyMiniFactoryLink.filingAddress(own: cdn, remembered: nil) == nil)
        #expect(MyMiniFactoryLink.filingAddress(own: nil, remembered: cdn) == nil)
    }
}
