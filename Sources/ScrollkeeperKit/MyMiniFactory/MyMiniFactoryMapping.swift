import Foundation
import ScrollkeeperFiles

/// Turns the user's MyMiniFactory downloads into what the library is made of.
public enum MyMiniFactoryMapping {
    /// Title keys and package identifiers of MyMiniFactory's start with this, so none equals one of Paizo's.
    public static let keyPrefix = "mmf-"

    /// True for a title key no other store knows.
    public static func isMyMiniFactoryKey(_ key: String) -> Bool { key.hasPrefix(keyPrefix) }

    /// The entitlement of one download. A zip is listed as the archive it is, so its PDFs are unpacked into the
    /// edition's folder.
    static func entitlement(for download: MyMiniFactoryDownload) -> Entitlement {
        var entitlement = Entitlement(
            packageID: packageID(for: download), displayName: displayName(download.fileName), source: .myMiniFactory
        )
        entitlement.providedBySKU = titleKey(for: download)
        entitlement.productName = entitlement.displayName
        entitlement.fileName = download.fileName
        let link = download.objectID.isEmpty
            ? nil : MyMiniFactoryLink(objectID: download.objectID, archiveID: download.archiveID)
        entitlement.filePath = link?.address ?? Self.libraryAddress
        entitlement.assetCount = download.pdfPaths.count
        entitlement.dateGranted = download.dateAdded
        entitlement.dateUpdated = download.dateAdded
        return entitlement
    }

    /// What Scrollkeeper knows of a title only MyMiniFactory sells: its name.
    static func metadata(for download: MyMiniFactoryDownload) -> ProductMetadata {
        var metadata = ProductMetadata(sku: titleKey(for: download))
        metadata.name = displayName(download.fileName)
        return metadata
    }

    /// One per archive: `mmf-<object>-<archive>`, or `mmf-<object>` for an item with one archive. A download
    /// whose address gave no item number is known by its file name.
    static func packageID(for download: MyMiniFactoryDownload) -> String {
        guard !download.objectID.isEmpty else { return keyPrefix + "file-" + slug(download.fileName) }
        let archive = download.archiveID.isEmpty ? "" : "-" + download.archiveID
        return keyPrefix + download.objectID + archive
    }

    /// What its editions are grouped by: the Paizo SKU its file name starts with, so a book bought from both stores
    /// is one title; else `mmf-<object>`.
    static func titleKey(for download: MyMiniFactoryDownload) -> String {
        if let sku = paizoSKU(in: download.fileName) { return sku }
        guard !download.objectID.isEmpty else { return keyPrefix + "file-" + slug(download.fileName) }
        return keyPrefix + download.objectID
    }

    /// The SKU of the PDF a file name starts with: `PZO14502-E Hellfire…` → `PZO14502E`, and `PZO12001 Pathfinder
    /// Player Core` → `PZO12001E`, since only the PDF is sold there and Paizo's PDF SKUs end in E.
    static func paizoSKU(in fileName: String) -> String? {
        let match = leadingSKU.captures(in: fileName)
        guard match.count > 1, !match[1].isEmpty else { return nil }
        return "PZO" + match[1] + "E"
    }

    /// The file name without its extension, a leading SKU or a trailing "PDF": `PZO12001 Pathfinder Player
    /// Core.zip` → `Pathfinder Player Core`.
    static func displayName(_ fileName: String) -> String {
        let stem = (fileName as NSString).deletingPathExtension
        let name = trailingPDF.removingMatches(in: leadingSKU.removingMatches(in: stem))
            .trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? stem : name
    }

    /// Where the user's MyMiniFactory library is, for a download whose own address is unknown.
    public static let libraryAddress = "https://www.myminifactory.com/library"

    private static func slug(_ fileName: String) -> String {
        let stem = (fileName as NSString).deletingPathExtension.lowercased()
        let words = stem.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        return words.joined(separator: "-")
    }

    /// Not an older SKU with a part number (`PZO9500-6E`), which would be another product's.
    private static let leadingSKU = TextPattern(#"^\s*PZO(\d{4,5})(?:-?E)?(?![-0-9])\b\s*"#)
    private static let trailingPDF = TextPattern(#"\s+PDF\s*$"#)
}
