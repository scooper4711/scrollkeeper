import Foundation
import ScrollkeeperFiles

/// A title that needs metadata, and the image to use when the storefront has no cover for it.
public struct MetadataRequest: Sendable, Equatable {
    public var sku: String
    public var fallbackImageURL: String

    public init(sku: String, fallbackImageURL: String = "") {
        self.sku = sku
        self.fallbackImageURL = fallbackImageURL
    }
}

/// Metadata a store other than Paizo's gives for title keys.
public typealias MetadataFallback = @Sendable ([String]) async -> [ProductMetadata]

/// Fetches storefront metadata and cover artwork for batches of SKUs.
public struct MetadataSynchronizer: Sendable {
    private let storefront: StorefrontClient
    private let http: HTTPClient
    private let covers: CoverStore
    private let fallback: MetadataFallback

    /// `fallback` describes the titles the Paizo storefront doesn't know.
    public init(storefront: StorefrontClient, http: HTTPClient, covers: CoverStore,
                fallback: @escaping MetadataFallback = { _ in [] }) {
        self.storefront = storefront
        self.http = http
        self.covers = covers
        self.fallback = fallback
    }

    /// Metadata for every requested SKU: the storefront's, else the fallback's. A SKU that neither knows gets a
    /// record with only the fallback image, so it is not asked for again. Returns nothing when the storefront
    /// cannot be reached, so that the batch is tried again later. Keys only another store knows skip the storefront.
    public func fetch(_ requests: [MetadataRequest]) async -> [ProductMetadata] {
        let storeSKUs = requests.map(\.sku).filter { !LibrarySource.isStoreOnlyKey($0) }
        var found: [ProductMetadata] = []
        if !storeSKUs.isEmpty {
            guard let fetched = try? await storefront.fetchMetadata(skus: storeSKUs) else { return [] }
            found = fetched.filter { !$0.isEmpty }
        }
        let unknown = Set(requests.map(\.sku)).subtracting(found.map(\.sku))
        found += unknown.isEmpty ? [] : await fallback(unknown.sorted())
        let bySKU = Dictionary(found.map { ($0.sku, $0) }, uniquingKeysWith: { first, _ in first })
        let metadata = requests.compactMap { request in
            var product = bySKU[request.sku] ?? ProductMetadata(sku: request.sku)
            if product.coverURL.isEmpty {
                product.coverURL = request.fallbackImageURL
            }
            return product
        }
        await downloadCovers(for: metadata)
        // A title only another store knows, which it couldn't describe yet, gets no record, so it is asked for again.
        return metadata.filter { bySKU[$0.sku] != nil || !LibrarySource.isStoreOnlyKey($0.sku) }
    }

    private func downloadCovers(for metadata: [ProductMetadata]) async {
        await withTaskGroup(of: Void.self) { group in
            for product in metadata where !covers.hasCover(sku: product.sku) {
                group.addTask { await downloadCover(for: product) }
            }
        }
    }

    /// Downloads and stores the product's cover; does nothing when it has no cover or the download fails.
    func downloadCover(for product: ProductMetadata) async {
        guard let url = URL(string: product.coverURL),
              let response = try? await http.send(.get(url)),
              response.isSuccess, !response.data.isEmpty
        else { return }
        covers.store(response.data, sku: product.sku)
    }
}
