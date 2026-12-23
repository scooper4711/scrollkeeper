import Foundation

/// The part of the library the sidebar selects.
public enum LibraryScope: Hashable, Sendable {
    case all
    case downloaded
    case productLine(ProductLine)
    case gameSystem(GameSystem)
    case tag(String)
    /// The titles with an edition from this store.
    case source(LibrarySource)
}

/// Which titles have files on disk, and which of those Paizo has updated since.
public struct LibraryDownloads: Equatable, Sendable {
    /// Titles with at least one file downloaded.
    public var downloaded: Set<String>
    /// Titles with a download that is older than Paizo's current file.
    public var outdated: Set<String>

    public init(downloaded: Set<String> = [], outdated: Set<String> = []) {
        self.downloaded = downloaded
        self.outdated = outdated
    }
}

/// Which titles to keep by the state of their downloads.
public enum DownloadFilter: Sendable, CaseIterable {
    case downloaded
    case notDownloaded
    case updateAvailable

    public var label: String {
        switch self {
        case .downloaded: "Downloaded"
        case .notDownloaded: "Not Downloaded"
        case .updateAvailable: "Update Available"
        }
    }

    func matches(_ item: LibraryTitle, in downloads: LibraryDownloads) -> Bool {
        switch self {
        case .downloaded: downloads.downloaded.contains(item.id)
        case .notDownloaded: !downloads.downloaded.contains(item.id)
        case .updateAvailable: downloads.outdated.contains(item.id)
        }
    }
}

/// What the user is looking for: a sidebar scope, filters and search words. A title passes a filter when it has any of
/// the filter's values, or when the filter has none, and it must pass every filter.
public struct LibraryQuery: Equatable, Sendable {
    public var scope = LibraryScope.all
    public var searchText = ""
    public var gameSystems: Set<GameSystem> = []
    public var productLines: Set<ProductLine> = []
    /// Uppercased file formats such as `PDF`.
    public var formats: Set<String> = []
    /// Keep titles written for any of these character levels. A title without a level passes only when this is empty.
    public var levels: Set<Int> = []
    public var downloadStates: Set<DownloadFilter> = []
    /// Keep titles with an edition from any of these stores; a title bought from two stores matches both.
    public var sources: Set<LibrarySource> = []

    public init() {}

    /// True when a filter besides the sidebar scope and search text is set.
    public var hasFilters: Bool { !activeFilters.isEmpty }

    /// What each filter in use asks for, such as "Bounties, Maps" and "Level 1, 2, 3", in the panel's order.
    public var activeFilters: [String] {
        [
            LibrarySource.allCases.filter(sources.contains).map(\.label),
            GameSystem.sorted(gameSystems).map(\.label),
            ProductLine.allCases.filter(productLines.contains).map(\.label),
            formats.sorted(),
            levels.isEmpty ? [] : ["Level " + levels.sorted().map(String.init).joined(separator: ", ")],
            DownloadFilter.allCases.filter(downloadStates.contains).map(\.label)
        ].filter { !$0.isEmpty }.map { $0.joined(separator: ", ") }
    }

    public mutating func clearFilters() {
        var cleared = LibraryQuery()
        cleared.scope = scope
        cleared.searchText = searchText
        self = cleared
    }

    public func filter(_ items: [LibraryTitle], downloads: LibraryDownloads) -> [LibraryTitle] {
        let words = searchText.lowercased().split(separator: " ").map(String.init)
        return items.filter { item in
            matchesScope(item, isDownloaded: downloads.downloaded.contains(item.id))
                && matchesFilters(item, downloads: downloads)
                && words.allSatisfy(item.searchText.contains)
        }
    }

    private func matchesScope(_ item: LibraryTitle, isDownloaded: Bool) -> Bool {
        switch scope {
        case .all: true
        case .downloaded: isDownloaded
        case let .productLine(line): item.classification.productLine == line
        case let .gameSystem(system): item.classification.gameSystem == system
        case let .tag(tag): item.tags.contains(tag)
        case let .source(source): item.sources.contains(source)
        }
    }

    /// Forgets the store filter and a store scope, as when only one store is left.
    public mutating func clearSource() {
        sources = []
        if case .source = scope {
            scope = .all
        }
    }

    private func matchesFilters(_ item: LibraryTitle, downloads: LibraryDownloads) -> Bool {
        gameSystems.allows([item.classification.gameSystem])
            && productLines.allows([item.classification.productLine])
            && formats.allows(item.classification.formats)
            && levels.allows(item.classification.levelRange.map(Array.init) ?? [])
            && (downloadStates.isEmpty || downloadStates.contains { $0.matches(item, in: downloads) })
            && sources.allows(item.sources)
    }

    /// What a filter's row says is chosen, in the words of Field Guide's filters: "Any", "Maps" or "3 Chosen".
    public static func choiceLabel(_ chosen: [String]) -> String {
        chosen.count > 1 ? "\(chosen.count) Chosen" : chosen.first ?? "Any"
    }
}

private extension Set {
    /// Whether a title with these values passes the filter: it has a chosen one, or nothing is chosen.
    func allows(_ values: @autoclosure () -> [Element]) -> Bool { isEmpty || !isDisjoint(with: values()) }
}

/// Counts shown beside the sidebar entries, and the values the filters offer.
public struct LibraryFacets: Equatable, Sendable {
    public var total = 0
    public var downloaded = 0
    public var productLines: [ProductLine: Int] = [:]
    public var gameSystems: [GameSystem: Int] = [:]
    public var tags: [String: Int] = [:]
    public var formats: [String] = []
    /// Titles with an edition from each store.
    public var sources: [LibrarySource: Int] = [:]

    public init() {}

    public init(items: [LibraryTitle], downloadedIDs: Set<String>) {
        total = items.count
        downloaded = items.filter { downloadedIDs.contains($0.id) }.count
        var formatSet = Set<String>()
        for item in items {
            productLines[item.classification.productLine, default: 0] += 1
            gameSystems[item.classification.gameSystem, default: 0] += 1
            item.tags.forEach { tags[$0, default: 0] += 1 }
            item.sources.forEach { sources[$0, default: 0] += 1 }
            formatSet.formUnion(item.classification.formats)
        }
        formats = formatSet.sorted()
    }

    /// The games of the library's titles, in the order they are listed.
    public var sortedGameSystems: [GameSystem] { GameSystem.sorted(gameSystems.keys) }

    public var sortedTags: [String] {
        tags.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public func count(for scope: LibraryScope) -> Int {
        switch scope {
        case .all: total
        case .downloaded: downloaded
        case let .productLine(line): productLines[line] ?? 0
        case let .gameSystem(system): gameSystems[system] ?? 0
        case let .tag(tag): tags[tag] ?? 0
        case let .source(source): sources[source] ?? 0
        }
    }
}
