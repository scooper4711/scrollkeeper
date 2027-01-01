import Foundation

/// The beginnings that many titles of a library share, such as "Pathfinder Flip-Mat Classics" in "Pathfinder Flip-Mat
/// Classics: Town Square", so that a list can show them apart from what tells the titles from each other (#229).
///
/// Worked out for the whole library at once; asking for one title only looks it up.
struct SharedBeginnings: Equatable, Sendable {
    /// A title in two: `beginning` and `rest` leave out the colon between them.
    struct Parts: Equatable, Sendable {
        var beginning: String
        var rest: String
    }

    /// How many different titles have to share a beginning.
    static let fewestTitles = 5

    private let partsByTitle: [String: Parts]

    /// A title that is there twice, such as one bought in two stores, counts once. Titles and beginnings that differ
    /// only in case or spaces count as the same one; each title keeps its own spelling.
    init(titles: some Sequence<String>) {
        var found: [String: Parts] = [:]
        for title in Set(titles) { found[title] = Self.split(title) }
        let groups = Dictionary(grouping: found.keys) { Self.comparable(found[$0]?.beginning ?? "") }
        let shared = Set(groups.values.filter { Set($0.map(Self.comparable)).count >= Self.fewestTitles }.joined())
        partsByTitle = found.filter { shared.contains($0.key) }
    }

    /// The title in two, or nil when too few titles share its beginning.
    func parts(of title: String) -> Parts? { partsByTitle[title] }

    /// Splits at the first colon before a space, or before the first number such as "#163" or "4-P1", whichever comes
    /// first. Paizo writes a scenario's number with and without the number sign.
    /// Nil for a title with nothing before or after that place, which stays whole.
    private static func split(_ title: String) -> Parts? {
        let colon = title.firstRange(of: /:\s/)
        let number = title.firstRange(of: /\s(?:#[0-9]|[0-9]+[A-Z]?-(?:[0-9]+[A-Z]?|[A-Z][0-9]?)(?:[:\s]|$))/)
        let end = min(colon?.lowerBound ?? title.endIndex, number?.lowerBound ?? title.endIndex)
        guard end < title.endIndex else { return nil }
        let restStart = end == colon?.lowerBound ? title.index(after: end) : end
        let parts = Parts(beginning: title[..<end].trimmingCharacters(in: .whitespaces),
                          rest: title[restStart...].trimmingCharacters(in: .whitespaces))
        return parts.beginning.isEmpty || parts.rest.isEmpty ? nil : parts
    }

    private static func comparable(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
