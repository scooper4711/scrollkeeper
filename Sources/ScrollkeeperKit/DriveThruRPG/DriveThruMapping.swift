import Foundation
import ScrollkeeperFiles

/// What Scrollkeeper keeps about one DriveThruRPG product: the Paizo SKU it was matched to, if any, and the
/// product details mapped to `ProductMetadata`, which titles without a Paizo SKU are classified from.
public struct DriveThruProductInfo: Codable, Sendable, Equatable {
    public var productID: String
    /// Paizo's SKU of the product's PDF (`PZO13010E`), or empty when it isn't a Paizo product.
    public var paizoSKU: String
    /// Keyed by `titleKey`.
    public var metadata: ProductMetadata

    public init(productID: String, paizoSKU: String, metadata: ProductMetadata) {
        self.productID = productID
        self.paizoSKU = paizoSKU
        self.metadata = metadata
        self.metadata.sku = titleKey
    }

    /// What its editions are grouped by: the Paizo SKU, so a book bought from both stores is one title, or
    /// `dtrpg-<productId>`.
    public var titleKey: String { paizoSKU.isEmpty ? Self.keyPrefix + productID : paizoSKU }

    /// Title keys and package identifiers of DriveThruRPG's start with this, so none equals one of Paizo's.
    public static let keyPrefix = "dtrpg-"

    /// True for a title key no other store knows.
    public static func isDriveThruKey(_ key: String) -> Bool { key.hasPrefix(keyPrefix) }
}

/// Turns listing items and product details into what the library is made of.
enum DriveThruMapping {
    /// Extensions of the files that make an item a library item; Roll20 and other VTT listings have none.
    static let libraryExtensions: Set<String> = ["pdf", "epub", "zip"]

    /// True for an item worth listing: one with a document or an archive. Bundles have no files of their own, and
    /// virtual tabletop listings no document.
    static func isLibraryItem(_ item: DriveThruOrderProduct) -> Bool {
        item.files.contains { libraryExtensions.contains(fileExtension($0.fileName)) }
    }

    /// The product name without the store's format suffix: `Player Core | PDF` → `Player Core`.
    static func productName(_ name: String) -> String {
        formatSuffix.removingMatches(in: name).trimmingCharacters(in: .whitespaces)
    }

    /// One entitlement for each file of the item.
    static func entitlements(for item: DriveThruOrderProduct, info: DriveThruProductInfo) -> [Entitlement] {
        let name = productName(item.name)
        return item.files.map { file in
            var entitlement = Entitlement(
                packageID: DriveThruProductInfo.keyPrefix + item.orderProductID + "-" + file.index,
                displayName: item.files.count == 1 ? name : "\(name) - \(fileLabel(file))",
                source: .driveThruRPG
            )
            entitlement.providedBySKU = info.titleKey
            entitlement.productName = name
            entitlement.productImageURLs = info.metadata.coverURL.isEmpty ? [] : [info.metadata.coverURL]
            entitlement.fileName = file.fileName
            let location = DriveThruFileLocation(orderProductID: item.orderProductID, fileIndex: file.index)
            entitlement.filePath = location.path
            entitlement.categoryPath = names(in: item.filters, group: DriveThruFilter.productType)
            entitlement.dateGranted = item.purchaseDate
            entitlement.dateUpdated = file.dateChanged ?? item.fileLastModified
            entitlement.checksum = file.checksum
            return entitlement
        }
    }

    /// The product's details as storefront metadata. Without details (a product taken off sale), what the listing
    /// says.
    static func metadata(
        item: DriveThruOrderProduct, product: DriveThruProductRecord?, endpoints: DriveThruEndpoints
    ) -> ProductMetadata {
        var metadata = ProductMetadata(sku: "")
        metadata.name = productName(nonEmpty(product?.name) ?? item.name)
        metadata.summary = HTMLText.plain(nonEmpty(product?.descriptionHTML) ?? item.shortDescription)
        metadata.coverURL = endpoints.imageAddress(nonEmpty(product?.imagePath) ?? item.imagePath)
        metadata.brand = brand(categories: product?.categories ?? [], filters: item.filters)
        if isPaizoInfinitePathfinder(item: item, name: metadata.name), !editionMark.matches(metadata.brand) {
            metadata.brand = "Pathfinder 2E"
        }
        metadata.categoryPath = names(in: item.filters, group: DriveThruFilter.productType)
        metadata.author = product?.authors.joined(separator: ", ") ?? ""
        metadata.pageCount = product?.pageCount ?? 0
        if metadata.author.isEmpty {
            metadata.author = AuthorParser.parse(metadata.summary)
        }
        return metadata
    }

    /// Paizo's own brand category ("Pathfinder 2E Remaster") when the product has one, else the rule system with
    /// its edition written as the classifier reads it ("Pathfinder Second Edition Core" → "Pathfinder 2E Core").
    static func brand(categories: [String], filters: [DriveThruFilter]) -> String {
        if let paizoBrand = categories.first(where: paizoBrand.matches) {
            return paizoBrand
        }
        return names(in: filters, group: DriveThruFilter.ruleSystem).map(withShortEdition)
            .joined(separator: ruleSystemSeparator)
    }

    /// Between the rule systems of a product that has several.
    static let ruleSystemSeparator = " / "

    /// Paizo's Pathfinder Infinite products (art packs, creator resources) name no edition on DriveThruRPG: their
    /// rule system is "Pathfinder / Starfinder" or missing. Pathfinder Infinite opened in 2021, under Second Edition,
    /// so they are taken as 2E rather than left to the title rules, which read a plain "Pathfinder" as First Edition.
    static func isPaizoInfinitePathfinder(item: DriveThruOrderProduct, name: String) -> Bool {
        item.publisherID == DriveThruSKUResolver.paizoPublisherID && pathfinderInfinite.matches(name)
    }

    private static func withShortEdition(_ name: String) -> String {
        firstEdition.replacingMatches(in: secondEdition.replacingMatches(in: name, with: "2E"), with: "1E")
    }

    private static func nonEmpty(_ text: String?) -> String? {
        text?.isEmpty == false ? text : nil
    }

    private static func names(in filters: [DriveThruFilter], group: String) -> [String] {
        filters.filter { $0.group == group && !$0.name.isEmpty }.map(\.name)
    }

    private static func fileLabel(_ file: DriveThruFile) -> String {
        file.title.isEmpty ? (file.fileName as NSString).deletingPathExtension : file.title
    }

    private static func fileExtension(_ name: String) -> String {
        (name as NSString).pathExtension.lowercased()
    }

    private static let formatSuffix = TextPattern(#"\s*\|\s*(PDF|ePub|Digital|Print)\s*$"#)
    private static let paizoBrand = TextPattern(#"\b(Pathfinder|Starfinder)\b.*\b[12]E\b"#)
    private static let secondEdition = TextPattern(#"\bSecond Edition\b"#)
    private static let editionMark = TextPattern(#"\b[12]E\b"#)
    /// "Pathfinder Infinite" and "Pathfinder Society Infinite", also as two of Paizo's art packs misspell it.
    private static let pathfinderInfinite = TextPattern(#"\bPathfinder (Society )?In(i)?finite\b"#)
    /// Infinite in either spelling.
    static let infinite = TextPattern(#"\bIn(i)?finite\b"#)
    private static let firstEdition = TextPattern(#"\bFirst Edition\b"#)
}
