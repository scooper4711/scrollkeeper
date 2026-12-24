import Foundation

/// The details of the products in the DriveThruRPG library, fetched once per product and kept in
/// `dtrpgproducts.json`. The listing has no SKU, so every product is looked up when it first appears.
///
/// A book the customer owns stays classified when DriveThruRPG takes it off sale: details learned earlier are
/// kept, and a product refused from the start is described from the listing, which keeps its name, cover, short
/// description, rule system and product type, and a Paizo book is still matched to its SKU by name.
actor DriveThruProductCatalog {
    static let fileName = "dtrpgproducts.json"
    /// Raised when what is kept changes meaning; every product is then looked up again, keeping what was known
    /// when the lookup is refused.
    static let version = 1
    /// After DriveThruRPG stays busy, products aren't looked up for this long; the listing describes them meanwhile.
    static let busyPause: TimeInterval = 600

    private let client: DriveThruCatalogClient
    private let resolver: DriveThruSKUResolver
    private let endpoints: DriveThruEndpoints
    private let file: URL
    private let now: @Sendable () -> Date
    private var known: [String: DriveThruProductInfo]?
    /// Products kept by an older version, to be looked up again.
    private var stale: Set<String> = []
    private var pausedUntil = Date.distantPast
    /// True once a lookup has given details since launch. Until then a refusal isn't kept: DriveThruRPG refusing
    /// every product means a blocked client or a changed API, not that every book left sale.
    private var hasSeenDetails = false
    /// Products refused before any lookup gave details, described from the listing. They are kept as soon as one
    /// does, wherever in the listing it comes: the oldest purchases, listed first, are the likeliest off sale.
    private var refusedBeforeDetails: [String: DriveThruProductInfo] = [:]

    init(client: DriveThruCatalogClient, resolver: DriveThruSKUResolver, endpoints: DriveThruEndpoints,
         directory: URL, now: @escaping @Sendable () -> Date = { Date() }) {
        self.client = client
        self.resolver = resolver
        self.endpoints = endpoints
        file = directory.appending(path: Self.fileName)
        self.now = now
    }

    /// The details of each item's product, by product id; products not known yet are looked up first. A lookup
    /// that failed gives details from the listing, which are not kept, so the product is looked up again.
    func info(for items: [DriveThruOrderProduct]) async -> [String: DriveThruProductInfo] {
        var products = loaded()
        var learned = false
        for item in items where needsLookUp(item.productID, in: products) && !Task.isCancelled {
            let found = await lookUp(item, kept: products[item.productID])
            products[item.productID] = found.info
            if found.isFinal {
                keep(found.info)
                learned = true
            }
        }
        if hasSeenDetails, !refusedBeforeDetails.isEmpty {
            refusedBeforeDetails.values.forEach(keep)
            refusedBeforeDetails = [:]
            learned = true
        }
        if learned {
            save()
        }
        return products
    }

    private func keep(_ info: DriveThruProductInfo) {
        known?[info.productID] = info
        stale.remove(info.productID)
    }

    /// The metadata of the products whose title key is among `keys`.
    func metadata(forKeys keys: [String]) -> [ProductMetadata] {
        let wanted = Set(keys)
        return loaded().values.filter { wanted.contains($0.titleKey) }.map(\.metadata)
    }

    /// Deletes what is kept of the products without one of these title keys: another account's, or all of them.
    func forget(keeping titleKeys: Set<String>) {
        let kept = loaded().filter { titleKeys.contains($0.value.titleKey) }
        known = kept
        stale.formIntersection(kept.keys)
        refusedBeforeDetails = refusedBeforeDetails.filter { titleKeys.contains($0.value.titleKey) }
        if kept.isEmpty {
            try? FileManager.default.removeItem(at: file)
        } else {
            save()
        }
    }

    private func needsLookUp(_ productID: String, in products: [String: DriveThruProductInfo]) -> Bool {
        products[productID] == nil || stale.contains(productID)
    }

    private func lookUp(_ item: DriveThruOrderProduct, kept: DriveThruProductInfo?) async -> FoundInfo {
        guard now() >= pausedUntil else { return await described(item, kept: kept, isFinal: false) }
        let product: DriveThruProductRecord?
        do {
            product = try await client.fetchProduct(item.productID)
        } catch {
            if case DriveThruError.busy = error {
                pausedUntil = now().addingTimeInterval(Self.busyPause)
            }
            return await described(item, kept: kept, isFinal: false)
        }
        if product == nil, let kept {
            // Taken off sale since it was looked up: what was learned then still holds.
            return FoundInfo(info: kept, isFinal: true)
        }
        hasSeenDetails = hasSeenDetails || product != nil
        let found = await described(item, product: product)
        if product == nil, !hasSeenDetails, found.isFinal {
            refusedBeforeDetails[item.productID] = found.info
            return FoundInfo(info: found.info, isFinal: false)
        }
        return found
    }

    /// The product described from its details or, without them, from the listing. Final unless `isFinal` says
    /// otherwise or the Paizo store couldn't be asked for the SKU.
    private func described(
        _ item: DriveThruOrderProduct, product: DriveThruProductRecord? = nil, kept: DriveThruProductInfo? = nil,
        isFinal: Bool = true
    ) async -> FoundInfo {
        if let kept {
            return FoundInfo(info: kept, isFinal: false)
        }
        let sku = await resolver.paizoSKU(for: item, product: product)
        let metadata = DriveThruMapping.metadata(item: item, product: product, endpoints: endpoints)
        let info = DriveThruProductInfo(productID: item.productID, paizoSKU: sku ?? "", metadata: metadata)
        return FoundInfo(info: info, isFinal: isFinal && sku != nil)
    }

    private struct FoundInfo {
        let info: DriveThruProductInfo
        let isFinal: Bool
    }

    private func loaded() -> [String: DriveThruProductInfo] {
        if let known {
            return known
        }
        let stored = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(StoredProducts.self, from: $0) }
        let products = stored?.products ?? [:]
        if (stored?.version ?? Self.version) < Self.version {
            stale = Set(products.keys)
        }
        known = products
        return products
    }

    private func save() {
        guard let known else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let directory = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stored = StoredProducts(version: Self.version, products: known)
        try? encoder.encode(stored).write(to: file, options: .atomic)
    }
}

/// `dtrpgproducts.json`: the version that wrote it and the products by product id.
struct StoredProducts: Codable {
    var version: Int
    var products: [String: DriveThruProductInfo]
}
