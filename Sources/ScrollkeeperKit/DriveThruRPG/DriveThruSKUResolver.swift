import Foundation

/// Finds Paizo's SKU of a DriveThruRPG product, so that it is classified, and grouped, as the same book from
/// paizo.com is.
struct DriveThruSKUResolver: Sendable {
    /// Paizo's publisher number on DriveThruRPG. It also covers Pathfinder and Starfinder Infinite community titles.
    static let paizoPublisherID = "5549"

    let storefront: StorefrontClient

    /// The SKU, empty when the product isn't Paizo's, or nil when the Paizo store couldn't be asked (try again).
    ///
    /// DriveThruRPG gives the SKU for most Paizo products and leaves it empty for some (Lost Omens: Cheliax,
    /// Infernal Inheritance). Those are looked up by name in the Paizo store, and a hit counts only when the names
    /// agree and the SKU is the PDF's (it ends in E; the print edition's doesn't).
    func paizoSKU(for item: DriveThruOrderProduct, product: DriveThruProductRecord?) async -> String? {
        let given = (product?.sku ?? "").trimmingCharacters(in: .whitespaces).uppercased()
        if given.hasPrefix("PZO") {
            return given
        }
        guard item.publisherID == Self.paizoPublisherID, !Self.infinite.matches(item.name) else { return "" }
        let name = Self.comparable(DriveThruMapping.productName(item.name))
        guard let found = try? await storefront.searchProducts(term: DriveThruMapping.productName(item.name)) else {
            return nil
        }
        let match = found.first { product in
            let isPDF = product.sku.uppercased().hasSuffix("E")
            return isPDF && Self.namesAgree(store: Self.comparable(product.name), dtrpg: name)
        }
        return match?.sku.uppercased() ?? ""
    }

    /// Paizo's names often start with the game's name where DriveThruRPG's don't.
    private static func namesAgree(store: String, dtrpg: String) -> Bool {
        !dtrpg.isEmpty && [dtrpg, "pathfinder" + dtrpg, "starfinder" + dtrpg].contains(store)
    }

    /// Letters and digits only, without a trailing "PDF" or a "(PFRPG)" marker.
    private static func comparable(_ name: String) -> String {
        TitleNormalizer.comparisonKey(noise.removingMatches(in: name))
    }

    private static let infinite = TextPattern(#"\bInfinite\b"#)
    private static let noise = TextPattern(#"\(PFRPG\)|\(PF2E?\)|\s+PDF\s*$"#)
}
