import Foundation

/// Reads DriveThruRPG's JSON, which can hold raw control characters inside strings.
enum DriveThruJSON {
    static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        try JSONDecoder().decode(type, from: sanitized(data))
    }

    /// Turns every control byte into a space. Outside strings they are whitespace either way, inside strings JSON
    /// forbids them raw, and no byte of a multi-byte UTF-8 character is below 0x20.
    static func sanitized(_ data: Data) -> Data {
        Data(data.map { $0 < 0x20 ? 0x20 : $0 })
    }

    /// Reads `2024-05-01T12:34:56-05:00`; nil for anything else.
    static func date(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        return try? Date(text, strategy: .iso8601)
    }
}

extension KeyedDecodingContainer {
    /// The value, or nil when it is missing, null or of another type: one odd field never fails a page.
    func lenient<Value: Decodable>(_ type: Value.Type, _ key: Key) -> Value? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }

    /// A text or number field as text; empty when missing.
    func text(_ key: Key) -> String {
        lenient(FlexibleString.self, key)?.value ?? ""
    }

    /// The elements of an array field that could be read; empty when missing.
    func elements<Element: Decodable>(_ type: Element.Type, _ key: Key) -> [Element] {
        (lenient([Lossy<Element>].self, key) ?? []).compactMap(\.wrapped)
    }
}

/// One item of the library listing: a product the customer bought, with its files.
struct DriveThruOrderProduct: Decodable, Sendable, Equatable {
    var orderProductID: String
    var productID: String
    var name: String
    var publisherID: String
    var purchaseDate: Date?
    var fileLastModified: Date?
    var files: [DriveThruFile]
    var filters: [DriveThruFilter]
    var imagePath: String

    /// True when the item and every file have the identifiers that make each file's package identifier unique.
    var isIdentified: Bool {
        !orderProductID.isEmpty && !productID.isEmpty && files.allSatisfy { !$0.index.isEmpty }
            && Set(files.map(\.index)).count == files.count
    }

    private enum CodingKeys: String, CodingKey {
        case orderProductId, productId, name, publisher, fileLastModified, files, filters, product, order
    }

    /// The listing's own short description of the product; it stays when the product is taken off sale.
    var shortDescription: String

    private struct Nested: Decodable {
        let publisherId: FlexibleString?
        let image: String?
        let dateCreated: String?
        let description: ListedDescription?
    }

    private struct ListedDescription: Decodable {
        let shortDescription: String?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        orderProductID = container.text(.orderProductId)
        productID = container.text(.productId)
        name = container.lenient(String.self, .name) ?? ""
        publisherID = container.lenient(Nested.self, .publisher)?.publisherId?.value ?? ""
        purchaseDate = DriveThruJSON.date(container.lenient(Nested.self, .order)?.dateCreated)
        fileLastModified = DriveThruJSON.date(container.lenient(String.self, .fileLastModified))
        files = container.elements(DriveThruFile.self, .files)
        filters = container.elements(DriveThruFilter.self, .filters)
        let product = container.lenient(Nested.self, .product)
        imagePath = product?.image ?? ""
        shortDescription = product?.description?.shortDescription ?? ""
    }
}

/// One file of an order product.
struct DriveThruFile: Decodable, Sendable, Equatable {
    var index: String
    var fileName: String
    var title: String
    /// The MD5 of the newest checksum given; empty when none is.
    var checksum: String
    var dateChanged: Date?

    private enum CodingKeys: String, CodingKey {
        case index, filename, title, checksums
    }

    private struct Checksum: Decodable {
        let checksum: String?
        let checksumDate: String?

        var date: Date { DriveThruJSON.date(checksumDate) ?? .distantPast }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        index = container.text(.index)
        fileName = container.lenient(String.self, .filename) ?? ""
        title = container.lenient(String.self, .title) ?? ""
        let newest = container.elements(Checksum.self, .checksums).max { $0.date < $1.date }
        checksum = newest?.checksum ?? ""
        dateChanged = DriveThruJSON.date(newest?.checksumDate)
    }
}

/// A filter value of the listing, such as Rule System: Pathfinder Second Edition Core.
struct DriveThruFilter: Decodable, Sendable, Equatable {
    var group: String
    var name: String

    static let ruleSystem = "Rule System"
    static let productType = "Product Type"
    static let format = "Format"

    private enum CodingKeys: String, CodingKey {
        case parentName, name
    }

    init(group: String, name: String) {
        self.group = group
        self.name = name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        group = container.lenient(String.self, .parentName) ?? ""
        name = container.lenient(String.self, .name) ?? ""
    }
}

/// What `products/{id}` tells about a product. Every field is optional in practice.
struct DriveThruProductRecord: Decodable, Sendable, Equatable {
    var sku: String
    var name: String
    var descriptionHTML: String
    var authors: [String]
    var pageCount: Int
    var imagePath: String
    var categories: [String]

    private enum CodingKeys: String, CodingKey {
        case sku, authors, pagecount, image, description, categories
    }

    private struct Description: Decodable {
        let name: String?
        let description: String?
    }

    private struct Category: Decodable {
        let descriptions: [Lossy<DriveThruNamed>]?

        var name: String? { descriptions?.first?.wrapped?.name }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sku = container.lenient(String.self, .sku) ?? ""
        let description = container.lenient(Description.self, .description)
        name = description?.name ?? ""
        descriptionHTML = description?.description ?? ""
        authors = container.lenient([String].self, .authors) ?? []
        pageCount = Int(container.text(.pagecount)) ?? 0
        imagePath = container.lenient(String.self, .image) ?? ""
        categories = container.elements(Category.self, .categories).compactMap(\.name)
    }
}

/// A record with a name, as category descriptions are.
private struct DriveThruNamed: Decodable {
    let name: String?
}
