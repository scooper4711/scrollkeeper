import Foundation
@testable import ScrollkeeperKit
import Testing

/// Holds the rules to `Tests/RuleCases/rules.json`. To add a case, or after changing a rule on purpose, run
/// `RECORD_RULE_CASES=1 swift test --filter recordsWhatTheRulesGive` and read the file's diff: it is the change.
@Suite struct RuleCaseTests {
    private static let environment = ProcessInfo.processInfo.environment

    private let cases: RuleCases
    private let recorded: RuleCases

    init() throws {
        cases = try RuleCases.load()
        recorded = cases.recorded()
    }

    @Test(.enabled(if: environment["RECORD_RULE_CASES"] == nil))
    func theRulesGiveWhatTheFileSays() {
        expectSame(cases.classify, recorded.classify)
        expectSame(cases.levelRange, recorded.levelRange)
        expectSame(cases.normalizeTitle, recorded.normalizeTitle)
        expectSame(cases.group, recorded.group)
        expectSame(cases.dates, recorded.dates)
        expectSame(cases.search, recorded.search)
        expectSame(cases.sortKey, recorded.sortKey)
        expectSame(cases.sharedBeginnings, recorded.sharedBeginnings)
    }

    /// The two spellings of é look the same, and an editor may quietly turn one into the other.
    @Test func theCasesHoldAnAccentAsOneAndAsTwoCharacters() {
        let combiningAcute: Unicode.Scalar = "\u{301}"
        let titles = cases.search.map(\.input.entitlement.displayName.unicodeScalars)
        let searches = cases.search.map(\.input.search.unicodeScalars)
        let libraries = cases.sharedBeginnings.flatMap(\.input.titles).map(\.unicodeScalars)
        let beginnings = cases.sharedBeginnings.flatMap { $0.expected ?? [] }
            .compactMap { $0?.beginning.unicodeScalars }

        for texts in [titles, searches, libraries, beginnings] {
            #expect(texts.contains { $0.contains(combiningAcute) })
            #expect(texts.contains { $0.contains("\u{E9}") })
        }
    }

    @Test(.enabled(if: environment["RECORD_RULE_CASES"] != nil))
    func recordsWhatTheRulesGive() throws {
        try Self.write(recorded, to: RuleCases.file)
    }

    /// Names a case only once per rule, so a failure in either app points at one case.
    private func expectSame<Input, Result>(
        _ cases: [RuleCase<Input, Result>], _ recorded: [RuleCase<Input, Result>]
    ) {
        #expect(!cases.isEmpty)
        #expect(Set(cases.map(\.name)).count == cases.count, "two cases have the same name")
        for (stored, current) in zip(cases, recorded) {
            #expect(stored.expected == current.expected, "\(stored.name)")
        }
    }

    private static func write(_ cases: RuleCases, to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try (encoder.encode(cases) + Data("\n".utf8)).write(to: file, options: .atomic)
    }
}
