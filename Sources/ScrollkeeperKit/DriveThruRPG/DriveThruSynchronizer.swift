import Foundation

/// Walks the DriveThruRPG listing. It has no total and lists the oldest order first, so every sync reads every
/// page, in order, until a short one. A library is a few pages, and file changes come with each listing, so this
/// also finds updated files: no lookups one file at a time.
struct DriveThruSynchronizer: Sendable {
    static let attemptsPerPage = CatalogSynchronizer.attemptsPerPage

    let client: DriveThruCatalogClient
    let products: DriveThruProductCatalog

    /// Hands each page's entitlements to `onPage`. When some items couldn't be read at all, throws after the last
    /// page, so the store keeps what it didn't see instead of dropping it.
    func fetchAll(onPage: @escaping SyncPageHandler) async throws {
        var number = 1
        var fetched = 0
        var unreadable = 0
        while true {
            let page = try await fetchWithRetry(number)
            unreadable += page.unreadable
            let entitlements = try await entitlements(of: page)
            fetched += entitlements.count
            // No total: the progress counts pages.
            await onPage(
                SyncPage(entitlements: entitlements, fetchedCount: fetched, totalCount: 0, pageNumber: number)
            )
            guard page.items.count + page.unreadable >= DriveThruEndpoints.pageSize else { break }
            number += 1
        }
        if unreadable > 0 {
            let operation = "Reading \(unreadable) items of the DriveThruRPG library"
            throw DriveThruError.unexpectedResponse(operation: operation)
        }
    }

    private func entitlements(of page: DriveThruPage) async throws -> [Entitlement] {
        let items = page.items.filter(DriveThruMapping.isLibraryItem)
        let info = await products.info(for: items)
        try Task.checkCancellation()
        return items.flatMap { item in
            info[item.productID].map { DriveThruMapping.entitlements(for: item, info: $0) } ?? []
        }
    }

    private func fetchWithRetry(_ number: Int) async throws -> DriveThruPage {
        let operation = "Loading DriveThruRPG library page \(number)"
        var lastError: Error = DriveThruError.unexpectedResponse(operation: operation)
        for _ in 0..<Self.attemptsPerPage {
            try Task.checkCancellation()
            do {
                return try await client.fetchPage(number)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
            }
        }
        throw lastError
    }
}
