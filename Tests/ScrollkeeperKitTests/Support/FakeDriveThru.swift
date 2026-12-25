import Foundation
@testable import ScrollkeeperKit

/// Registers handlers on a `StubHTTPClient` that behave like DriveThruRPG's library API. Product ids are public
/// catalog ids; order product ids are invented.
struct FakeDriveThru {
    static let api = "https://api.drivethrurpg.com/api/vBeta/"
    static let key = "TEST-APPLICATION-KEY"
    static let downloadHost = "https://watermark.drivethrurpg.invalid/"

    let http: StubHTTPClient

    /// Sign-in that accepts `key`, handing out `tokens` one after another (the last one again when they run out),
    /// and answers 496 for any other key.
    func installSignIn(tokens: [String] = [FakeDriveThru.validToken()]) {
        let issued = CallCounter()
        http.on("POST \(Self.api)auth_key") { request in
            guard FakePaizo.queryValue("applicationKey", in: request) == Self.key else {
                return HTTPResponse(data: Data(), statusCode: 496, finalURL: request.url)
            }
            let token = tokens[min(issued.next(), tokens.count - 1)]
            return HTTPResponse(data: Fixtures.jsonData(["token": token, "refreshToken": "r", "refreshTokenTTL": 1]))
        }
    }

    /// The listing in pages of `pageSize`. Requests without one of `acceptedTokens` get 401.
    func installLibrary(_ items: [[String: Any]], pageSize: Int = 50, acceptedTokens: Set<String>? = nil) {
        let encoded = items.map(Fixtures.jsonString)
        http.on("GET \(Self.api)order_products?") { request in
            if let acceptedTokens, !acceptedTokens.contains(request.value(forHTTPHeaderField: "Authorization") ?? "") {
                return HTTPResponse(data: Data(), statusCode: 401, finalURL: request.url)
            }
            let number = FakePaizo.queryValue("page", in: request).flatMap { Int($0) } ?? 1
            let start = min((number - 1) * pageSize, encoded.count)
            let page = encoded[start..<min(start + pageSize, encoded.count)].joined(separator: ",")
            return HTTPResponse(data: Data("[\(page)]".utf8), finalURL: request.url)
        }
    }

    /// Product details by product id; any other id answers 403, as a product taken off sale does.
    func installProducts(_ products: [String: [String: Any]]) {
        let encoded = products.mapValues(Fixtures.jsonString)
        http.on("GET \(Self.api)products/") { request in
            let productID = request.url?.lastPathComponent ?? ""
            guard let product = encoded[productID] else {
                return HTTPResponse(data: Data(), statusCode: 403, finalURL: request.url)
            }
            return HTTPResponse(data: Data(product.utf8), finalURL: request.url)
        }
    }

    /// `prepare` answers "Preparing" and `check` answers it `preparingChecks` times more before the link.
    func installDownload(orderProductID: String, preparingChecks: Int = 1, contents: String = "%PDF-dtrpg") {
        let checks = CallCounter()
        let link = Self.downloadHost + orderProductID
        let preparing = Fixtures.jsonString(["status": "Preparing download...", "progress": "0.00", "url": ""])
        let ready = Fixtures.jsonString(["status": "Complete", "progress": "1.00", "url": link])
        http.on("GET \(Self.api)order_products/\(orderProductID)/prepare", text: preparing)
        http.on("GET \(Self.api)order_products/\(orderProductID)/check") { request in
            let answer = checks.next() < preparingChecks ? preparing : ready
            return HTTPResponse(data: Data(answer.utf8), finalURL: request.url)
        }
        http.on(link, text: contents)
    }

    /// The Paizo storefront, answering product queries from `products` (SKU → node) and searches from `searches`
    /// (term → SKU and name of each hit).
    func installStorefront(products: [String: [String: Any]] = [:], searches: [String: [(String, String)]] = [:]) {
        let answers = searches.mapValues { Fixtures.jsonString(Self.searchAnswer($0)) }
        http.on("GET https://store.paizo.com/", text: #"{"graphql_token":"anonymous-token"}"#)
        http.on("https://cdn.example/", text: "jpeg-bytes")
        http.on("https://api.drivethrurpg.com/images/", text: "webp-bytes")
        let nodes = products.mapValues(Fixtures.jsonString)
        http.on("POST https://store.paizo.com/graphql") { request in
            let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any]
            let variables = body?["variables"] as? [String: String] ?? [:]
            if let term = variables["term"] {
                return HTTPResponse(data: Data((answers[term] ?? Fixtures.jsonString(Self.searchAnswer([]))).utf8))
            }
            let entries = variables.map { name, sku in "\"p\(name.dropFirst())\": \(nodes[sku] ?? "null")" }
            return HTTPResponse(data: Data("{\"data\": {\"site\": {\(entries.joined(separator: ", "))}}}".utf8))
        }
    }

    static func searchAnswer(_ hits: [(String, String)]) -> [String: Any] {
        let edges = hits.map { ["node": ["sku": $0.0, "name": $0.1]] }
        return ["data": ["site": ["search": ["searchProducts": ["products": ["edges": edges]]]]]]
    }

    /// One time for the whole run, so that asking twice gives the same token.
    private static let tokenExpiry = Date().addingTimeInterval(6 * 3_600)

    static func validToken(label: String = "dt") -> String {
        FakePaizo.makeToken(expiresAt: tokenExpiry, label: label)
    }

    /// One file of a listing item.
    struct File: Sendable {
        var index: Int
        var name: String
        var title = ""
        var checksum = "0123456789abcdef"
    }

    /// One listing item, with one PDF unless `files` are given.
    static func item(
        orderProductID: String, productID: String, name: String, publisherID: Int = 5_549,
        files: [File] = [], filters: [(String, String)] = [], shortDescription: String = ""
    ) -> [String: Any] {
        let fileRecords: [[String: Any]] = (files.isEmpty ? [File(index: 0, name: "book.pdf")] : files).map {
            ["index": $0.index, "filename": $0.name, "title": $0.title, "size": 0,
             "checksums": [["checksum": $0.checksum, "checksumDate": "2026-08-12T10:00:00-05:00"]]]
        }
        return [
            "orderProductId": Int(orderProductID) ?? 0, "productId": Int(productID) ?? 0, "name": name,
            "datePurchased": NSNull(), "fileLastModified": "2026-08-12T09:00:00-05:00",
            "order": ["dateCreated": "2026-09-01T12:00:00-05:00", "orderId": 1],
            "publisher": ["publisherId": publisherID, "name": "Publisher"],
            "product": ["image": "\(publisherID)/\(productID).webp",
                        "description": ["name": name, "shortDescription": shortDescription]],
            "files": fileRecords,
            "filters": filters.map { ["parentName": $0.0, "name": $0.1] }
        ]
    }

    /// A product's details. `categories` are the names DriveThruRPG files it under.
    static func product(
        sku: String, name: String, categories: [String] = ["Paizo"], authors: [String] = [], pageCount: Any = "64",
        description: String = "<p>An adventure for 1st- through 4th-level characters.</p>"
    ) -> [String: Any] {
        [
            "sku": sku, "authors": authors, "pagecount": pageCount, "image": "5549/cover.webp",
            "description": ["name": name, "description": description],
            "categories": categories.map { ["descriptions": [["name": $0]]] }
        ]
    }
}

/// Counts calls across threads. `@unchecked Sendable`: the count is guarded by `lock`.
final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    /// The number of earlier calls.
    func next() -> Int {
        lock.withLock {
            defer { count += 1 }
            return count
        }
    }
}
