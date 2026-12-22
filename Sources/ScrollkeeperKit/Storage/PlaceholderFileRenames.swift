import Foundation

/// A file downloaded while its edition still had a placeholder name (#40) is kept under that name. These moves give it
/// the edition's name now, so it still counts as downloaded. Each stays in its title's folder, and none replaces a
/// file that is already there.
enum PlaceholderFileRenames {
    struct Move: Equatable {
        let from: URL
        let to: URL
    }

    /// The moves for `items`, whose `original` entitlements are as the library gave them.
    static func moves(for items: [LibraryTitle], original: [Entitlement], locator: FileLocator) -> [Move] {
        let originals = Dictionary(original.map { ($0.packageID, $0) }, uniquingKeysWith: { first, _ in first })
        return items.filter { PlaceholderNames.affectedSKUs.contains($0.sku) }.flatMap { item in
            var former = item
            former.editions = item.editions.map { edition in
                var formerEdition = edition
                formerEdition.entitlement = originals[edition.id] ?? edition.entitlement
                return formerEdition
            }
            return zip(item.editions, former.editions).compactMap { edition, formerEdition in
                move(from: locator.target(for: formerEdition, in: former), to: locator.target(for: edition, in: item))
            }
        }
    }

    /// Makes the moves, skipping any that fail; returns how many were made.
    @discardableResult
    static func perform(_ moves: [Move], fileManager: FileManager = .default) -> Int {
        moves.filter { (try? fileManager.moveItem(at: $0.from, to: $0.to)) != nil }.count
    }

    private static func move(from former: DownloadTarget, to current: DownloadTarget) -> Move? {
        let manager = FileManager.default
        guard former.localURL != current.localURL, manager.fileExists(atPath: former.localURL.path),
              !manager.fileExists(atPath: current.localURL.path) else { return nil }
        return Move(from: former.localURL, to: current.localURL)
    }
}
