import Foundation
@testable import ScrollkeeperKit
@testable import ScrollkeeperUI

/// The cases of `Tests/RuleCases/rules.json`: what goes into each rule and all that comes out. Scrollkeeper for Android
/// tests its port against the same file, so a changed rule shows there too.
struct RuleCases: Codable {
    var classify: [RuleCase<ClassifyInput, ClassifyResult>]
    var levelRange: [RuleCase<LevelInput, [Int]>]
    var normalizeTitle: [RuleCase<TitleInput, NormalizedTitle>]
    var group: [RuleCase<GroupInput, [GroupedTitle]>]
    var dates: [RuleCase<DateInput, String>]
    var search: [RuleCase<SearchInput, Bool>]
    var sortKey: [RuleCase<TitleInput, String>]
    var sharedBeginnings: [RuleCase<LibraryTitlesInput, [TitleParts?]>]

    static let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "RuleCases/rules.json")

    static func load() throws -> RuleCases {
        try JSONDecoder().decode(RuleCases.self, from: Data(contentsOf: file))
    }

    /// The same cases with what the rules give today.
    func recorded() -> RuleCases {
        RuleCases(
            classify: classify.map { $0.recorded { $0.result } },
            levelRange: levelRange.map { $0.recorded { $0.result } },
            normalizeTitle: normalizeTitle.map { $0.recorded { $0.normalized } },
            group: group.map { $0.recorded { $0.result } },
            dates: dates.map { $0.recorded { $0.result } },
            search: search.map { $0.recorded { $0.result } },
            sortKey: sortKey.map { $0.recorded { LibraryTitle.naturalSortKey($0.title) } },
            sharedBeginnings: sharedBeginnings.map { $0.recorded { $0.result } }
        )
    }
}

/// One case. An `expected` of null means that the rule finds nothing.
struct RuleCase<Input: Codable, Result: Codable & Equatable>: Codable {
    var name: String
    var input: Input
    var expected: Result?

    func recorded(_ rule: (Input) -> Result?) -> RuleCase {
        RuleCase(name: name, input: input, expected: rule(input))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(input, forKey: .input)
        try container.encode(expected, forKey: .expected)
    }
}

/// A title and what its store says about it; what is left out is empty.
struct ClassifyInput: Codable {
    var title: String
    var sku: String?
    var name: String?
    var brand: String?
    var categoryPath: [String]?
    var summary: String?
    var startingLevel: String?
    var formats: [String]?

    var result: ClassifyResult {
        var metadata = ProductMetadata(sku: sku ?? "")
        metadata.name = name ?? ""
        metadata.brand = brand ?? ""
        metadata.categoryPath = categoryPath ?? []
        metadata.summary = summary ?? ""
        metadata.startingLevel = startingLevel ?? ""
        return ClassifyResult(Classifier().classify(
            ClassificationInput(title: title, sku: sku ?? "", metadata: metadata, formats: formats ?? [])
        ))
    }
}

struct ClassifyResult: Codable, Equatable {
    var gameSystem: String
    var gameSystemLabel: String
    var productLine: String
    var series: String
    var number: Int?
    var part: String
    var season: Int?
    var levelRange: [Int]?
    var levelLabel: String
    var formats: [String]

    init(_ classification: Classification) {
        gameSystem = classification.gameSystem.id
        gameSystemLabel = classification.gameSystem.label
        productLine = classification.productLine.rawValue
        series = classification.series
        number = classification.number
        part = classification.part
        season = classification.season
        levelRange = classification.levelRange?.bounds
        levelLabel = classification.levelLabel
        formats = classification.formats
    }

    /// Writes null for what the classifier didn't find, rather than leaving it out.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(gameSystem, forKey: .gameSystem)
        try container.encode(gameSystemLabel, forKey: .gameSystemLabel)
        try container.encode(productLine, forKey: .productLine)
        try container.encode(series, forKey: .series)
        try container.encode(number, forKey: .number)
        try container.encode(part, forKey: .part)
        try container.encode(season, forKey: .season)
        try container.encode(levelRange, forKey: .levelRange)
        try container.encode(levelLabel, forKey: .levelLabel)
        try container.encode(formats, forKey: .formats)
    }
}

/// Text to read levels from, or the store's Starting Level field.
struct LevelInput: Codable {
    var text: String?
    var field: String?

    var result: [Int]? {
        (field.map(LevelRangeParser.parseField) ?? LevelRangeParser.parse(text ?? ""))?.bounds
    }
}

struct TitleInput: Codable {
    var title: String

    var normalized: NormalizedTitle {
        NormalizedTitle(
            baseTitle: TitleNormalizer.baseTitle(title), comparisonKey: TitleNormalizer.comparisonKey(title)
        )
    }
}

/// All titles of a library. The result has each one's two parts in the same order, null for one that stays whole.
struct LibraryTitlesInput: Codable {
    var titles: [String]

    var result: [TitleParts?] {
        let beginnings = SharedBeginnings(titles: titles)
        return titles.map { title in
            beginnings.parts(of: title).map { TitleParts(beginning: $0.beginning, rest: $0.rest) }
        }
    }
}

struct TitleParts: Codable, Equatable {
    var beginning: String
    var rest: String
}

struct NormalizedTitle: Codable, Equatable {
    var baseTitle: String
    var comparisonKey: String
}

/// A date of the library's listing, or the store's Release Date field. The result is in UTC.
struct DateInput: Codable {
    var library: String?
    var releaseDay: String?

    var result: String? {
        let date = releaseDay.map(PaizoDateParser.parseReleaseDay) ?? PaizoDateParser.parse(library ?? "")
        return date?.formatted(.iso8601)
    }
}

/// One account's packages, in the order the store lists them.
struct GroupInput: Codable {
    var entitlements: [Package]

    struct Package: Codable {
        var packageID: String
        var displayName: String
        var providedBySKU: String?
        var productSKUs: [String]?
        var productName: String?
        var fileName: String?
        var assetCount: Int
        var source: LibrarySource?

        var entitlement: Entitlement {
            var entitlement = Entitlement(packageID: packageID, displayName: displayName, source: source ?? .paizo)
            entitlement.providedBySKU = providedBySKU ?? ""
            entitlement.productSKUs = productSKUs ?? []
            entitlement.productName = productName ?? ""
            entitlement.fileName = fileName ?? ""
            entitlement.assetCount = assetCount
            return entitlement
        }
    }

    var result: [GroupedTitle] {
        EntitlementGrouper().makeItems(from: CatalogSnapshot(entitlements: entitlements.map(\.entitlement)))
            .map(GroupedTitle.init)
    }
}

/// Words typed in the search field, and the one title they may find.
struct SearchInput: Codable {
    var search: String
    var entitlement: GroupInput.Package
    var author: String?
    var summary: String?
    var tags: [String]?

    var result: Bool {
        var query = LibraryQuery()
        query.searchText = search
        return !query.filter(EntitlementGrouper().makeItems(from: snapshot), downloads: LibraryDownloads()).isEmpty
    }

    private var snapshot: CatalogSnapshot {
        let sku = entitlement.providedBySKU ?? ""
        var metadata = ProductMetadata(sku: sku)
        metadata.author = author ?? ""
        metadata.summary = summary ?? ""
        return CatalogSnapshot(
            entitlements: [entitlement.entitlement], metadata: [sku: metadata], tags: [sku: tags ?? []]
        )
    }
}

struct GroupedTitle: Codable, Equatable {
    var id: String
    var sku: String
    var title: String
    var formats: [String]
    var editions: [GroupedEdition]

    init(_ title: LibraryTitle) {
        id = title.id
        sku = title.sku
        self.title = title.title
        formats = title.classification.formats
        editions = title.editions.map(GroupedEdition.init)
    }
}

struct GroupedEdition: Codable, Equatable {
    var id: String
    /// The package's name, which differs from the input where a placeholder was replaced.
    var displayName: String
    var kind: String
    var label: String
    var isUnpackedArchive: Bool
    var isSavedElsewhere: Bool

    init(_ edition: Edition) {
        id = edition.id
        displayName = edition.entitlement.displayName
        kind = String(describing: edition.kind)
        label = edition.label
        isUnpackedArchive = edition.isUnpackedArchive
        isSavedElsewhere = edition.isSavedElsewhere
    }
}

private extension ClosedRange<Int> {
    var bounds: [Int] { [lowerBound, upperBound] }
}
