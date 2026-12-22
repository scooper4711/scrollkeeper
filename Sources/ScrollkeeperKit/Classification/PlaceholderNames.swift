import Foundation

/// Gives sensible names to editions whose name in Paizo's library is a placeholder, such as "Test" or
/// "Accidental duplicate package - disregard", while the files behind them are the real thing.
///
/// A placeholder edition takes the name of a properly named edition of the same product with the same kind of
/// file (same file type and number of files), with its own update date added so the two can be told apart: the
/// placeholder edition is sometimes the newer one. Without such an edition, the name is built from the product
/// name the way Paizo names editions: "<product> - Single File" for a PDF, the product name otherwise.
///
/// Only the products listed in `affectedSKUs` are repaired, the two where Stephen met such names (#40), so no other
/// edition anywhere is renamed by a guess.
enum PlaceholderNames {
    /// Starfinder Player Core and Pathfinder Lost Omens: Draconic Codex.
    static let affectedSKUs: Set<String> = ["PZO22001E", "PZO13007E"]

    private static let placeholder = TextPattern(
        #"^\s*(test|tbd|placeholder)\s*$|\bdisregard\b|\bdo not (use|download)\b|\baccidental(ly)? (duplicate|upload)"#
    )

    static func isPlaceholder(_ displayName: String) -> Bool {
        placeholder.matches(displayName)
    }

    /// `entitlements` (one product's) with placeholder names replaced.
    static func repairing(_ entitlements: [Entitlement]) -> [Entitlement] {
        let named = entitlements.filter { !isPlaceholder($0.displayName) }
        return entitlements.map { entitlement in
            guard isRepaired(entitlement) else { return entitlement }
            var repaired = entitlement
            if let twin = named.first(where: { isSameKind($0, entitlement) }) {
                let twinName = twin.displayName.trimmingCharacters(in: .whitespaces)
                repaired.displayName = "\(twinName) (\(updated(entitlement)))"
            } else {
                repaired.displayName = entitlement.fileExtension == "pdf"
                    ? "\(entitlement.productName) - Single File" : entitlement.productName
            }
            return repaired
        }
    }

    /// True when `entitlement` is one whose name `repairing` replaces.
    static func isRepaired(_ entitlement: Entitlement) -> Bool {
        affectedSKUs.contains(entitlement.resolvedSKU) && isPlaceholder(entitlement.displayName)
            && !entitlement.productName.isEmpty
    }

    private static func isSameKind(_ first: Entitlement, _ second: Entitlement) -> Bool {
        first.fileExtension == second.fileExtension && first.assetCount == second.assetCount
    }

    /// "updated 2026-09-21", or the package ID when Paizo gives no date.
    private static func updated(_ entitlement: Entitlement) -> String {
        guard let date = entitlement.dateUpdated ?? entitlement.dateGranted else {
            return "package \(entitlement.packageID)"
        }
        return "updated " + dayFormatter.string(from: date)
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
