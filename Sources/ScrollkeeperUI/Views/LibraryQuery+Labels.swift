import ScrollkeeperKit

/// The filters in words, for the panel and the line above the titles.
extension LibraryQuery {
    /// What each filter in use asks for, such as "Bounties, Maps" and "Level 1, 2, 3", in the panel's order.
    var activeFilters: [String] {
        [
            LibrarySource.allCases.filter(sources.contains).map(\.label),
            GameSystem.sorted(gameSystems).map(\.label),
            ProductLine.allCases.filter(productLines.contains).map(\.label),
            formats.sorted(),
            levels.isEmpty ? [] : ["Level " + levels.sorted().map(String.init).joined(separator: ", ")],
            DownloadFilter.allCases.filter(downloadStates.contains).map(\.label)
        ].filter { !$0.isEmpty }.map { $0.joined(separator: ", ") }
    }

    /// What a filter's row says is chosen, in the words of Field Guide's filters: "Any", "Maps" or "3 Chosen".
    static func choiceLabel(_ chosen: [String]) -> String {
        chosen.count > 1 ? "\(chosen.count) Chosen" : chosen.first ?? "Any"
    }
}
