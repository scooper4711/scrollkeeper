import Foundation
@testable import ScrollkeeperKit
import Testing

@Suite struct ClassifierTests {
    private let classifier = Classifier()

    private func classify(_ title: String, sku: String = "", metadata: ProductMetadata = .empty) -> Classification {
        classifier.classify(ClassificationInput(title: title, sku: sku, metadata: metadata, formats: ["PDF"]))
    }

    @Test(arguments: [
        ("Pathfinder Adventure Path #175: Broken Tusk Moon (Quest for the Frozen Flame 1 of 3)",
         ProductLine.adventurePath),
        ("Pathfinder Adventure Path: War for the Crown Player's Guide", .adventurePath),
        ("Pathfinder Module: Cradle of Night", .adventure),
        ("Starfinder Adventure: Redshift Rally", .adventure),
        ("Pathfinder Society Scenario #3-25: Storming the Diamond Gate", .societyScenario),
        ("Starfinder Society Special #5-99: Battle for the Bulwark", .societyScenario),
        ("Starfinder Second Edition Playtest Scenario 2: It Came from the Vast!", .societyScenario),
        ("Starfinder Scenario #2-16: A Scoured Home", .societyScenario),
        ("Pathfinder Special: Race for the Runecarved Key", .societyScenario),
        ("Pathfinder Quest (Series 2) #17: Escorting a Mirage", .quest),
        ("Pathfinder Bounty #7: Cleanup Duty", .bounty),
        ("Starfinder One-Shot #1: Band on the Run", .oneShot),
        ("Pathfinder Flip-Mat Classics: Haunted Dungeon", .maps),
        ("Pathfinder Campaign Setting: Strange Aeons Poster Map Folio", .maps),
        ("Pathfinder Adventure Path: Iron Gods Interactive Maps", .maps),
        ("Pathfinder Pawns: Hell's Vengeance Pawn Collection", .pawns),
        ("Pathfinder Spell Cards: Arcane", .cards),
        ("Pathfinder Tales: Faithful Servants", .fiction),
        ("Pathfinder Player Companion: Blood of the Elements", .playerCompanion),
        ("Pathfinder Lost Omens World Guide", .setting),
        ("Pathfinder Roleplaying Game: Mythic Adventures (OGL)", .rulebook),
        ("Community Use Package: World Map", .communityUse),
        ("Godsrain Audiobook", .other)
    ])
    func detectsProductLineFromTitle(title: String, expected: ProductLine) {
        #expect(classify(title).productLine == expected)
    }

    /// #38: the Pathfinder Tales novel "Hell's Pawns" was sorted under Pawns.
    @Test func paizoEbookNovelsAreFictionWhateverTheirNamesSay() {
        #expect(classify("Hell's Pawns", sku: "PZOTEB0007E").productLine == .fiction)
        #expect(classify("Pathfinder Pawns: Hell's Vengeance Pawn Collection", sku: "PZO1031").productLine == .pawns)
    }

    @Test func characterSheetsAreGameAidsWhateverTheStoreFilesThemUnder() {
        var metadata = ProductMetadata(sku: "dtrpg-217835")
        metadata.categoryPath = ["Maps & Miniatures"]

        #expect(classify("Star Trek Adventures FREE character sheets", metadata: metadata).productLine == .gameAids)
    }

    @Test func playerOptionsAndMonstersMakeARulebookBeforeASetting() {
        var metadata = ProductMetadata(sku: "dtrpg-218524")
        metadata.categoryPath = ["Setting Guides", "Player Characters", "Enemies & Monsters"]

        #expect(classify("Klingon Armada Unity", metadata: metadata).productLine == .rulebook)
    }

    @Test(arguments: [
        (["Campaigns, Adventures & Modules", "Enemies & Monsters"], ProductLine.adventure),
        (["Maps & Miniatures", "Enemies & Monsters"], .maps)
    ])
    func monstersBesideAnAdventureOrMapsKeepThatType(categories: [String], expected: ProductLine) {
        var metadata = ProductMetadata(sku: "dtrpg-1")
        metadata.categoryPath = categories

        #expect(classify("Lair of the Beast", metadata: metadata).productLine == expected)
    }

    @Test func harnWorldBooksAreTheSettingNotAdventures() {
        #expect(classify("HarnWorld Master Module, 3rd Edition").productLine == .setting)
        #expect(classify("HârnWorld Master Module").productLine == .setting)
        #expect(classify("Pathfinder Module: Cradle of Night").productLine == .adventure)
    }

    @Test func starterSetIsARulebookWhateverTheStoreFilesItUnder() {
        var metadata = ProductMetadata(sku: "dtrpg-521508")
        metadata.categoryPath = ["Cards, Props, & Visual Aids"]

        #expect(classify("Vaesen Nordic Horror Roleplaying Starter Set", metadata: metadata).productLine == .rulebook)
        #expect(classify("Star Trek Adventures Quickstart").productLine == .rulebook)
    }

    @Test func cardPackIsCards() {
        var metadata = ProductMetadata(sku: "dtrpg-128668")
        metadata.categoryPath = ["Pets & Vehicles", "Campaigns, Adventures & Modules", "Gear & Equipment"]

        #expect(classify("Federation Commander: Klingon Ship Card Pack #1", metadata: metadata).productLine == .cards)
    }

    @Test func adventureEditionIsTheRulebooksNameNotAnAdventure() {
        var metadata = ProductMetadata(sku: "dtrpg-261539")
        metadata.categoryPath = ["All-in-One Rulebooks"]

        #expect(classify("Savage Worlds Adventure Edition", metadata: metadata).productLine == .rulebook)
    }

    @Test func putsPaizoPrintablesInTheirOwnLine() {
        let metadata = Fixtures.metadata(
            sku: "PZO14501E", categories: ["Pathfinder", "Adventures", "Paizo Printables PDFs"]
        )
        #expect(classify("Hellfire Crisis Adventure Pack 1", metadata: metadata).productLine == .printables)
        #expect(classify("Pathfinder Printables Over the Waves (Season 2) Adventure Pack 2").productLine == .printables)
    }

    @Test(arguments: [
        ("Pathfinder Printables Hellfire Crisis (Season 1) Adventure Pack 3", "Hellfire Crisis", 1, 3 as Int?),
        ("Pathfinder Printables Over the Waves (Season 2) BONUS Adventure Pack", "Over the Waves", 2, nil)
    ])
    func readsPrintablesSeriesSeasonAndPack(storeName: String, series: String, season: Int, pack: Int?) {
        var metadata = Fixtures.metadata(sku: "PZO14503E", categories: ["Paizo Printables PDFs"])
        metadata.name = storeName
        let classification = classify("Hellfire Crisis Adventure Pack 3", metadata: metadata)
        #expect(classification.series == series)
        #expect(classification.season == season)
        #expect(classification.number == pack)
    }

    @Test func readsPrintablesSeasonFromTheTitleWithoutAStoreName() {
        let classification = classify("Pathfinder Printables Over the Waves (Season 2) Adventure Pack 1")
        #expect(classification.series == "Over the Waves" && classification.season == 2 && classification.number == 1)
    }

    @Test func fallsBackToStoreCategoryForProductLine() {
        let metadata = Fixtures.metadata(sku: "PZO22005E", categories: ["Starfinder", "Rulebooks", "Digital Editions"])
        #expect(classify("Starfinder Galactic Ancestries", metadata: metadata).productLine == .rulebook)
    }

    @Test(arguments: [
        ("Pathfinder Society Scenario #7-08: The Haunted Corridor", "PZOPSS0708E", "", GameSystem.pathfinder1),
        ("Pathfinder Society Scenario #3-18: Delightful Disaster", "PZOPFS0318E", "", .pathfinder2),
        ("Starfinder Society Scenario #1-21: Breaching the Wreck", "PZOSFS0121E", "", .starfinder1),
        ("Starfinder Society Scenario #2-05: File Corrupted", "PZO260205E", "", .starfinder2),
        ("Starfinder Flip-Mat: Cantina (S2)", "", "", .starfinder2),
        ("Starfinder Pact Worlds", "PZO7107E", "Starfinder", .starfinder1),
        ("Starfinder Armory", "PZO7108E", "Starfinder 1E", .starfinder1),
        ("Pathfinder Society Scenario #8-06: Falling Sparks", "PZO160806E", "Pathfinder Society 2E", .pathfinder2),
        ("Pathfinder Society Scenario #8-06: Falling Sparks", "X", "Pathfinder Society 1E", .pathfinder1),
        ("Pathfinder Player Core", "PZO12001E", "Pathfinder 2E Remaster", .pathfinder2),
        ("Starfinder Society Scenario #1-01", "X", "Starfinder Society 2E", .starfinder2),
        ("Pathfinder Dark Archive", "PZO2111E", "Pathfinder 2E", .pathfinder2),
        ("Starfinder Galactic Ancestries", "X", "Starfinder 2E", .starfinder2),
        ("Pathfinder Adventure Path #169: Kindled Magic (Strength of Thousands 1 of 6)", "PZO90169E", "", .pathfinder2),
        ("Pathfinder Adventure Path #36: Sound of a Thousand Screams (Kingmaker 6 of 6)", "PZO9036E", "", .pathfinder1),
        ("Pathfinder NPC Core", "PZO12007E", "", .pathfinder2),
        ("Pathfinder Bounty #7: Cleanup Duty", "PZOPFB0007E", "", .pathfinder2),
        ("GameMastery Module D-1: Crown of the Kobold King (OGL)", "PZO9500-1E", "", .pathfinder1),
        ("Pathfinder Adventure Card Game: Rise of the Runelords Errata Cards", "PZO6000E", "", .cardGame),
        ("Liar's Blade", "PZO8510E", "", .other)
    ])
    func detectsGameSystem(title: String, sku: String, brand: String, expected: GameSystem) {
        let metadata = Fixtures.metadata(sku: sku, brand: brand)
        #expect(classify(title, sku: sku, metadata: metadata).gameSystem == expected)
    }

    @Test func recordsAdventurePathCampaignVolumeAndPart() {
        let result = classify("Pathfinder Adventure Path #81: Shifting Sands (Mummy\u{2019}s Mask 3 of 6)")
        #expect(result.series == "Mummy's Mask")
        #expect(result.number == 81)
        #expect(result.part == "3 of 6")
    }

    @Test func recordsCampaignOfUnnumberedAdventurePathProducts() {
        #expect(classify("Pathfinder Adventure Path: War for the Crown Player's Guide").series == "War for the Crown")
        #expect(classify("Pathfinder Hell's Destiny Adventure Path").series.isEmpty)
    }

    @Test func recordsSeasonForFirstEditionAndYearForSecond() {
        let first = classify("Pathfinder Society Scenario #7\u{2013}11: Ancients' Anguish", sku: "PZOPSS0711E")
        #expect(first.series == "Season 7")
        #expect(first.season == 7)
        #expect(first.number == 11)

        let second = classify("Pathfinder Society Scenario #4-13: Fortress of the Nail", sku: "PZOPFS0413E")
        #expect(second.series == "Year 4")

        let oldStyle = classify("Starfinder Society Scenario 1-12: Take the Bait", sku: "PZOSFS0112E")
        #expect(oldStyle.season == 1)
        #expect(oldStyle.number == 12)
    }

    @Test func scenarioWithoutNumberHasNoSeason() {
        let result = classify("Pathfinder Society Intro: Year of Boundless Wonder")
        #expect(result.season == nil)
        #expect(result.series.isEmpty)
    }

    @Test func recordsQuestAndBountyNumbers() {
        #expect(classify("Pathfinder Bounty #16: Boom Town Betrayal").number == 16)
        #expect(classify("Pathfinder Society Quest: Fane of Fangs (PFRPG)").number == nil)
    }

    /// Paizo's Starting Level is a bracket of its store's search: 1-4 also for an adventure from level 4 to 11.
    @Test(arguments: [
        ("A long journey for 4th- to 11th-level characters.", "1-4", 4...11),
        ("A sample adventure for four 8th-level characters.", "5-9", 8...8),
        ("\"Sample Echo,\" an adventure for 7th-level characters\nFor characters of 7th to 9th level", "5-9", 7...9),
        ("The adventure continues.", "10-14", 10...14)
    ])
    func prefersTheSummaryOverTheStorefrontStartingLevel(summary: String, field: String, levels: ClosedRange<Int>) {
        var metadata = Fixtures.metadata(sku: "S", summary: summary)
        metadata.startingLevel = field
        #expect(classify("Pathfinder Adventure Path #125: Sample", metadata: metadata).levelRange == levels)
    }

    @Test func readsLevelFromSummaryAndKeepsFormats() {
        let summary = "A Starfinder Society Scenario designed for 1st- through 2nd-level characters."
        let result = classify("Scenario", metadata: Fixtures.metadata(sku: "S", summary: summary))
        #expect(result.levelRange == 1...2)
        #expect(result.levelLabel == "1–2")
        #expect(result.formats == ["PDF"])
    }
}

@Suite struct AuthorParserTests {
    @Test(arguments: [
        ("A Pathfinder Society adventure for 1st-2nd level characters.\nWritten by Kate Baker.", "Kate Baker"),
        ("Written by Rigby Bendele and Jacob W. Michaels\nScenario tags", "Rigby Bendele and Jacob W. Michaels"),
        ("Written by Solomon St. John\nContent note", "Solomon St. John"),
        ("Written by Hilary Moon Murphy. The following maps are used", "Hilary Moon Murphy"),
        ("Chapter 1: \"Stolen Land\"\nby Tim Hitchcock\nThe adventure begins", "Tim Hitchcock"),
        ("\u{201C}The Ruined Clouds\u{201D} by Jason Keeley.\r\nAn archive of new creatures", "Jason Keeley"),
        ("written by Luis Loza, Ron Lundeen, and Mikhail Rekun", "Luis Loza, Ron Lundeen, and Mikhail Rekun"),
        ("by Vincent van Gogh and", "Vincent van Gogh"),
        ("Written by Ben McFarland, Steven Helt.Cover Art by Someone", "Ben McFarland, Steven Helt")
    ])
    func findsTheCreditedAuthors(summary: String, expected: String) {
        #expect(AuthorParser.parse(summary) == expected)
    }

    @Test(arguments: [
        "This map can be used by experienced GMs and novices alike.",
        "Created by cartographer Jason A. Engle",
        "Written by the kishalee",
        "A 224-page rulebook",
        ""
    ])
    func ignoresTextThatIsNotACredit(summary: String) {
        #expect(AuthorParser.parse(summary).isEmpty)
    }
}

@Suite struct LevelRangeParserTests {
    @Test(arguments: [("10-14", 10, 14), ("5", 5, 5), (" 1 \u{2013} 4 ", 1, 4)])
    func parsesTheStartingLevelField(value: String, low: Int, high: Int) {
        #expect(LevelRangeParser.parseField(value) == low...high)
    }

    @Test(arguments: ["", "Any", "1-2-3", "40", "9-3"])
    func ignoresStartingLevelFieldsThatAreNotLevels(value: String) {
        #expect(LevelRangeParser.parseField(value) == nil)
    }

    @Test(arguments: [
        ("designed for 9th- through 12th-level characters", 9, 12),
        ("A Pathfinder Society adventure for 5th-6th level characters, playable in 2-3 hours.", 5, 6),
        ("An adventure for 1st to 4th level characters", 1, 4),
        ("Pathfinder Society Scenario for Levels 5-8", 5, 8),
        ("Tier 1\u{2013}5", 1, 5),
        ("a deadly dungeon for 5th-level characters", 5, 5),
        ("written for four 1st-level characters", 1, 1),
        ("an adventure for four not-too-tidy 1st-level characters", 1, 1),
        ("an adventure for four 15th-level mythic characters", 15, 15),
        ("a sample adventure for four 4th- or 5th-level characters", 4, 5),
        ("covers the full range of levels from 1 to 20", 1, 20),
        ("made for four characters, starting at 10th level and growing until they reach 20th level", 10, 20),
        ("starting at 1st level and reaching 10th level at the end", 1, 10),
        ("A campaign for characters of 1st to 12th level. Part one is for four 1st-level characters.", 1, 1),
        ("A campaign for characters of 1st to 10th level. Part one is for four 1st-level characters.", 1, 1),
        ("For 1st to 10th level characters.", 1, 10),
        ("An adventure for 1st- to 20th-level characters.", 1, 20),
        ("An adventure for 1st - 12th level characters.", 1, 12),
        ("An adventure for 1 to 12 level characters.", 1, 12),
        ("A campaign for 1st to 12th level characters. Part one is for four 1st-level characters.", 1, 1),
        ("An adventure for 4 5th-level characters.", 5, 5),
        ("A campaign for levels 1-20.", 1, 20),
        ("For 1st to 9th level characters. It begins with a fight for 1st-level characters.", 1, 9)
    ])
    func parsesRanges(text: String, low: Int, high: Int) {
        #expect(LevelRangeParser.parse(text) == low...high)
    }

    @Test(arguments: ["A 224-page rulebook", "levels 30-40", "for 99th-level characters", "levels 8-3",
                      "a tower with 3 or 4 levels", "a cave of 2 to 3 levels"])
    func ignoresTextWithoutPlausibleLevels(text: String) {
        #expect(LevelRangeParser.parse(text) == nil)
    }

    @Test func singleLevelLabel() {
        var classification = Classification()
        #expect(classification.levelLabel.isEmpty)
        classification.levelRange = 5...5
        #expect(classification.levelLabel == "5")
    }
}
