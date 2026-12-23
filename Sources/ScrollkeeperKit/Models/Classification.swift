import Foundation

/// The game a title is for: one the classifier knows, or one named by DriveThruRPG or the user.
public struct GameSystem: Hashable, Sendable, Identifiable, Codable {
    /// A known game's fixed key ("pathfinder2"), or for another game its name folded, so names that differ only in
    /// case or spacing are one game.
    public let id: String
    public let label: String

    private init(id: String, label: String) {
        self.id = id
        self.label = label
    }

    public static let pathfinder1 = GameSystem(id: "pathfinder1", label: "Pathfinder 1E")
    public static let pathfinder2 = GameSystem(id: "pathfinder2", label: "Pathfinder 2E")
    public static let starfinder1 = GameSystem(id: "starfinder1", label: "Starfinder 1E")
    public static let starfinder2 = GameSystem(id: "starfinder2", label: "Starfinder 2E")
    public static let cardGame = GameSystem(id: "cardGame", label: "Adventure Card Game")
    public static let other = GameSystem(id: "other", label: "Other")

    /// The games the classifier knows, in the order they are listed.
    public static let known: [GameSystem] = [.pathfinder1, .pathfinder2, .starfinder1, .starfinder2, .cardGame, .other]

    /// The game called `name`: a known one when it is that game's key or label, in any case; otherwise a game of
    /// that name, with its spaces tidied. An empty name is Other.
    public static func named(_ name: String) -> GameSystem {
        let label = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let folded = fold(label)
        if folded.isEmpty {
            return .other
        }
        return known.first { fold($0.id) == folded || fold($0.label) == folded }
            ?? GameSystem(id: "game:" + folded, label: label)
    }

    /// True for a game the classifier knows.
    public var isKnown: Bool { Self.known.contains(self) }

    public var isSecondEdition: Bool { self == .pathfinder2 || self == .starfinder2 }

    /// Games in the order they are listed: the known ones, then the others by name, Other last.
    public static func sorted(_ games: some Sequence<GameSystem>) -> [GameSystem] {
        let unique = Set(games)
        let others = unique.filter { !$0.isKnown }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
        return known.filter { $0 != .other && unique.contains($0) } + others
            + (unique.contains(.other) ? [.other] : [])
    }

    public static func == (lhs: GameSystem, rhs: GameSystem) -> Bool { lhs.id == rhs.id }

    public func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Stored as a known game's key or another game's name, which `named` reads back.
    public init(from decoder: any Decoder) throws {
        self = Self.named(try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isKnown ? id : label)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

public enum ProductLine: String, Codable, Sendable, CaseIterable, Identifiable {
    case adventurePath
    case adventure
    case societyScenario
    case quest
    case bounty
    case oneShot
    case printables
    case rulebook
    case setting
    case playerCompanion
    case maps
    case pawns
    case cards
    /// Character sheets, GM screens, trackers and the like. The classifier gives it only to character sheets, by
    /// name: stores have no type for the rest that it could go by.
    case gameAids
    case fiction
    case communityUse
    case other

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .adventurePath: "Adventure Paths"
        case .adventure: "Adventures"
        case .societyScenario: "Society Scenarios"
        case .quest: "Quests"
        case .bounty: "Bounties"
        case .oneShot: "One-Shots"
        case .printables: "Paizo Printables"
        case .rulebook: "Rulebooks"
        case .setting: "Setting"
        case .playerCompanion: "Player Companions"
        case .maps: "Maps"
        case .pawns: "Pawns"
        case .cards: "Cards"
        case .gameAids: "Game Aids"
        case .fiction: "Fiction"
        case .communityUse: "Community Use"
        case .other: "Other"
        }
    }

    public var symbolName: String {
        switch self {
        case .adventurePath: "books.vertical"
        case .adventure: "book"
        case .societyScenario: "person.3"
        case .quest: "flag"
        case .bounty: "target"
        case .oneShot: "bolt"
        case .printables: "printer"
        case .rulebook: "text.book.closed"
        case .setting: "globe"
        case .playerCompanion: "person.text.rectangle"
        case .maps: "map"
        case .pawns: "figure.stand"
        case .cards: "rectangle.on.rectangle"
        case .gameAids: "doc.on.clipboard"
        case .fiction: "book.pages"
        case .communityUse: "person.2.wave.2"
        case .other: "square.grid.2x2"
        }
    }
}

/// The automatic classification of a title.
public struct Classification: Sendable, Equatable {
    public var gameSystem: GameSystem
    public var productLine: ProductLine
    /// Adventure path campaign, or "Season 3" / "Year 3" for society play.
    public var series: String
    /// Adventure path volume, or scenario, quest or bounty number.
    public var number: Int?
    /// Position within an adventure path campaign, such as "2 of 6".
    public var part: String
    public var season: Int?
    public var levelRange: ClosedRange<Int>?
    /// Uppercased file formats of the title's editions, such as `["PDF", "ZIP"]`.
    public var formats: [String]

    public init(gameSystem: GameSystem = .other, productLine: ProductLine = .other) {
        self.gameSystem = gameSystem
        self.productLine = productLine
        series = ""
        part = ""
        formats = []
    }

    public var levelLabel: String {
        guard let levelRange else { return "" }
        return levelRange.lowerBound == levelRange.upperBound
            ? "\(levelRange.lowerBound)"
            : "\(levelRange.lowerBound)–\(levelRange.upperBound)"
    }
}

/// The type and game system the user chose for a title, each nil while the automatic one stands.
public struct ClassificationChoice: Codable, Sendable, Equatable {
    public var gameSystem: GameSystem?
    public var productLine: ProductLine? {
        didSet { unknownProductLine = nil }
    }
    /// A type chosen in a later version, which this one doesn't know: the title keeps its automatic type here, and
    /// the choice is stored again as it was (#169).
    private var unknownProductLine: String?

    private enum CodingKeys: String, CodingKey { case gameSystem, productLine }

    public init(gameSystem: GameSystem? = nil, productLine: ProductLine? = nil) {
        self.gameSystem = gameSystem
        self.productLine = productLine
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        gameSystem = try container.decodeIfPresent(GameSystem.self, forKey: .gameSystem)
        let line = try container.decodeIfPresent(String.self, forKey: .productLine)
        productLine = line.flatMap(ProductLine.init)
        unknownProductLine = productLine == nil ? line : nil
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(gameSystem, forKey: .gameSystem)
        try container.encodeIfPresent(productLine?.rawValue ?? unknownProductLine, forKey: .productLine)
    }

    public var isEmpty: Bool { gameSystem == nil && productLine == nil && unknownProductLine == nil }

    /// The automatic classification with the chosen values in its place.
    func applied(to automatic: Classification) -> Classification {
        var classification = automatic
        classification.gameSystem = gameSystem ?? automatic.gameSystem
        classification.productLine = productLine ?? automatic.productLine
        return classification
    }
}
