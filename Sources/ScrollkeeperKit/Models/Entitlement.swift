import Foundation

/// One downloadable package the account owns, as listed by its store's library.
public struct Entitlement: Codable, Sendable, Equatable, Identifiable {
    /// Marker in the file path of packages kept in Paizo's older storage bucket.
    public static let legacyStorageMarker = "com.paizo.downloads.raw/"

    public var packageID: String
    public var displayName: String
    public var customerID: String
    public var providedBySKU: String
    public var productSKUs: [String]
    public var productName: String
    public var productImageURLs: [String]
    public var fileName: String
    public var filePath: String
    public var assetCount: Int
    public var categoryPath: [String]
    public var dateGranted: Date?
    public var dateUpdated: Date?
    /// The store that sells it. Catalogs stored before there was more than one store hold Paizo's only.
    public var source: LibrarySource
    /// The file's checksum where the store gives one; empty for Paizo, which doesn't.
    public var checksum: String

    public init(packageID: String, displayName: String, source: LibrarySource = .paizo) {
        self.packageID = packageID
        self.displayName = displayName
        customerID = ""
        providedBySKU = ""
        productSKUs = []
        productName = ""
        productImageURLs = []
        fileName = ""
        filePath = ""
        assetCount = 0
        categoryPath = []
        self.source = source
        checksum = ""
    }

    public var id: String { packageID }

    /// The product SKU this entitlement belongs to, or an empty string when Paizo gives none.
    public var resolvedSKU: String {
        ([providedBySKU] + productSKUs).first(where: Self.isUsableSKU) ?? ""
    }

    public var hasFile: Bool { !filePath.isEmpty && !fileName.isEmpty }

    public var isLegacyStorage: Bool { filePath.contains(Self.legacyStorageMarker) }

    /// True when the file is a zip archive holding the files the user actually wants.
    public var isArchive: Bool { fileExtension == "zip" }

    /// Lowercased file extension without the dot, or an empty string.
    public var fileExtension: String {
        (fileName as NSString).pathExtension.lowercased()
    }

    /// Takes over what a check found. What Paizo leaves out keeps its known value.
    mutating func apply(_ status: FileStatus) {
        dateUpdated = status.dateUpdated ?? dateUpdated
        if !status.fileName.isEmpty, !status.filePath.isEmpty {
            fileName = status.fileName
            filePath = status.filePath
        }
    }

    private static func isUsableSKU(_ sku: String) -> Bool {
        !sku.isEmpty && sku.lowercased() != "undefined"
    }
}

extension Entitlement {
    /// Decodes a stored entitlement. `source` and `checksum` came later, so a catalog without them loads as Paizo's.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        packageID = try container.decode(String.self, forKey: .packageID)
        displayName = try container.decode(String.self, forKey: .displayName)
        customerID = try container.decode(String.self, forKey: .customerID)
        providedBySKU = try container.decode(String.self, forKey: .providedBySKU)
        productSKUs = try container.decode([String].self, forKey: .productSKUs)
        productName = try container.decode(String.self, forKey: .productName)
        productImageURLs = try container.decode([String].self, forKey: .productImageURLs)
        fileName = try container.decode(String.self, forKey: .fileName)
        filePath = try container.decode(String.self, forKey: .filePath)
        assetCount = try container.decode(Int.self, forKey: .assetCount)
        categoryPath = try container.decode([String].self, forKey: .categoryPath)
        dateGranted = try container.decodeIfPresent(Date.self, forKey: .dateGranted)
        dateUpdated = try container.decodeIfPresent(Date.self, forKey: .dateUpdated)
        source = try container.decodeIfPresent(LibrarySource.self, forKey: .source) ?? .paizo
        checksum = try container.decodeIfPresent(String.self, forKey: .checksum) ?? ""
    }
}

/// One page of the library listing.
public struct LibraryPage: Sendable, Equatable {
    public var entitlements: [Entitlement]
    public var totalCount: Int
    public var tokenExpired: Bool

    public init(entitlements: [Entitlement], totalCount: Int, tokenExpired: Bool = false) {
        self.entitlements = entitlements
        self.totalCount = totalCount
        self.tokenExpired = tokenExpired
    }
}
