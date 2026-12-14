import Foundation

/// The details of the products in the DriveThruRPG library, fetched once per product and kept in
/// `dtrpgproducts.json`. The listing has no SKU, so every product is looked up when it first appears.
actor DriveThruProductCatalog {
    static let fileName = "dtrpgproducts.json"

    private let client: DriveThruCatalogClient
    private let resolver: DriveThruSKUResolver
    private let endpoints: DriveThruEndpoints
    private let file: URL
    private var known: [String: DriveThruProductInfo]?

    init(client: DriveThruCatalogClient, resolver: DriveThruSKUResolver, endpoints: DriveThruEndpoints,
         directory: URL) {
        self.client = client
        self.resolver = resolver
        self.endpoints = endpoints
        file = directory.appending(path: Self.fileName)
    }

    /// The details of each item's product, by product id; products not known yet are looked up first. A product
    /// whose lookup failed gets details from the listing alone, which are not kept, so it is looked up again.
    func info(for items: [DriveThruOrderProduct]) async -> [String: DriveThruProductInfo] {
        var products = loaded()
        var learned = false
        for item in items where products[item.productID] == nil && !Task.isCancelled {
            let (info, isFinal) = await lookUp(item)
            products[item.productID] = info
            if isFinal {
                known?[item.productID] = info
                learned = true
            }
        }
        if learned {
            save()
        }
        return products
    }

    /// The metadata of the products whose title key is among `keys`.
    func metadata(forKeys keys: [String]) -> [ProductMetadata] {
        let wanted = Set(keys)
        return loaded().values.filter { wanted.contains($0.titleKey) }.map(\.metadata)
    }

    /// Deletes what is kept, as when the account is removed.
    func forget() {
        known = [:]
        try? FileManager.default.removeItem(at: file)
    }

    private func lookUp(_ item: DriveThruOrderProduct) async -> (DriveThruProductInfo, isFinal: Bool) {
        var product: DriveThruProductRecord?
        var isFinal = true
        do {
            product = try await client.fetchProduct(item.productID)
        } catch {
            isFinal = false
        }
        let sku = await resolver.paizoSKU(for: item, product: product)
        let metadata = DriveThruMapping.metadata(item: item, product: product, endpoints: endpoints)
        let info = DriveThruProductInfo(productID: item.productID, paizoSKU: sku ?? "", metadata: metadata)
        return (info, isFinal && sku != nil)
    }

    private func loaded() -> [String: DriveThruProductInfo] {
        if let known {
            return known
        }
        let data = try? Data(contentsOf: file)
        let read = data.flatMap { try? JSONDecoder().decode([String: DriveThruProductInfo].self, from: $0) } ?? [:]
        known = read
        return read
    }

    private func save() {
        guard let known else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let directory = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? encoder.encode(known).write(to: file, options: .atomic)
    }
}
