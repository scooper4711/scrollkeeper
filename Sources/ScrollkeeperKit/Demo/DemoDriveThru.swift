import Foundation

/// The demo library's DriveThruRPG part: an invented third-party adventure, and a second copy of a demo Paizo book
/// whose SKU DriveThruRPG leaves empty, so the demo's Paizo store finds it by name and the two copies are one title.
/// Answered from inside the app; nothing reaches DriveThruRPG.
enum DemoDriveThru {
    struct Item {
        let orderProductID: String
        let productID: String
        let name: String
        let publisherID: Int
        let file: String
        let filters: [(group: String, name: String)]
        let summary: String
        let authors: [String]
    }

    /// Paizo's publisher number, so the demo's empty SKU is looked up in its Paizo store.
    static let paizoPublisherID = Int(DriveThruSKUResolver.paizoPublisherID) ?? 0
    static let key = "DEMO-APPLICATION-KEY"

    static let items = [
        Item(orderProductID: "500001", productID: "900001", name: "Sample Third-Party Adventure: The Sunken Vault",
             publisherID: 9_999, file: "adventure.pdf",
             filters: [("Rule System", "Pathfinder Second Edition Core"),
                       ("Product Type", "Campaigns, Adventures & Modules")],
             summary: "<p>A flooded dungeon for four 3rd-level characters.</p>", authors: ["Gray Example"]),
        Item(orderProductID: "500002", productID: "900002", name: "Sample Player Rulebook | PDF",
             publisherID: paizoPublisherID, file: "rulebook.pdf",
             filters: [("Rule System", "Pathfinder Second Edition Core"), ("Product Type", "All-in-One Rulebooks")],
             summary: "<p>Everything a player needs to build a hero.</p>", authors: [])
    ]

    /// DriveThruRPG's answer to `request`; 404 for what the demo doesn't know.
    static func response(to request: URLRequest) -> HTTPResponse {
        let text = answer(request)
        return HTTPResponse(data: Data((text ?? "").utf8), statusCode: text == nil ? 404 : 200, finalURL: request.url)
    }

    /// What DriveThruRPG's API would say to `request`, or nil for a request that isn't to it.
    static func answer(_ request: URLRequest) -> String? {
        let path = request.url?.path ?? ""
        guard request.url?.host == "api.drivethrurpg.com", path.hasPrefix("/api/vBeta/") else { return nil }
        let parts = path.dropFirst("/api/vBeta/".count).split(separator: "/").map(String.init)
        switch parts.first {
        case "auth_key": return json(["token": DemoHTTPClient.makeToken()])
        case "products": return parts.count > 1 ? product(parts[1]) : "[]"
        case "order_products" where parts.count > 2: return preparation(orderProductID: parts[1])
        case "order_products": return listing(page: DemoHTTPClient.queryValue("page", in: request) ?? "1")
        default: return nil
        }
    }

    /// The demo's Paizo store finds a demo book by its name, as Paizo's finds Cheliax.
    static func search(term: String) -> [String: Any] {
        let wanted = TitleNormalizer.comparisonKey(term)
        let hits = DemoCatalog.titles.filter { TitleNormalizer.comparisonKey($0.name) == wanted }
            .map { ["node": ["sku": $0.sku, "name": $0.name + " PDF"]] }
        return ["data": ["site": ["search": ["searchProducts": ["products": ["edges": hits]]]]]]
    }

    private static func listing(page: String) -> String {
        json(page == "1" ? items.map(record) : [])
    }

    private static func record(_ item: Item) -> [String: Any] {
        [
            "orderProductId": Int(item.orderProductID) ?? 0, "productId": Int(item.productID) ?? 0, "name": item.name,
            "fileLastModified": "2026-03-01T09:00:00-05:00", "order": ["dateCreated": "2026-03-02T09:00:00-05:00"],
            "publisher": ["publisherId": item.publisherID, "name": "Demo Publisher"],
            "product": ["image": "", "description": ["shortDescription": item.summary]],
            "files": [["index": 0, "filename": item.file, "title": "", "checksums": [[String: String]]()]],
            "filters": item.filters.map { ["parentName": $0.group, "name": $0.name] }
        ]
    }

    private static func product(_ productID: String) -> String? {
        guard let item = items.first(where: { $0.productID == productID }) else { return nil }
        return json([
            "sku": "", "authors": item.authors, "pagecount": NSNull(), "image": "",
            "description": ["name": DriveThruMapping.productName(item.name), "description": item.summary],
            "categories": [[String: Any]]()
        ])
    }

    private static func preparation(orderProductID: String) -> String? {
        guard let item = items.first(where: { $0.orderProductID == orderProductID }) else { return nil }
        return json(["status": "Complete", "progress": "1.00", "url": DemoFiles.address(of: item.file)])
    }

    private static func json(_ value: Any) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])) ?? Data()
        return String(bytes: data, encoding: .utf8) ?? ""
    }
}
