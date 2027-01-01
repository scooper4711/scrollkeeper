import Foundation
import ScrollkeeperFiles

/// Reads the character levels an adventure is written for from its summary.
enum LevelRangeParser {
    /// A volume of a longer adventure path may name the whole campaign's levels beside its own. A volume never covers
    /// as many as ten levels, so there its own single level counts. It is looked for outside the range, whose last
    /// level would be taken for one: "for 1st to 12th level characters".
    static func parse(_ text: String) -> ClosedRange<Int>? {
        let plain = TitleNormalizer.plainPunctuation(text)
        let range = rangePatterns.lazy.map { $0.captures(in: plain) }.first { levels($0) != nil }
        guard let range, let found = levels(range) else { return levels(singlePattern.captures(in: plain)) }
        let rest = plain.replacing(range[0], with: ". ")
        guard found.count >= 10, let single = levels(singlePattern.captures(in: rest)) else { return found }
        return single
    }

    private static func levels(_ captures: [String]) -> ClosedRange<Int>? {
        let numbers = captures.dropFirst().compactMap { Int($0) }
        guard let low = numbers.first, let high = numbers.last, isPlausible(low, high) else { return nil }
        return low...high
    }

    /// Parses the storefront's "Starting Level" field: `10-14` or `5`. It is a bracket of the store's search that the
    /// adventure starts in, not the levels it is written for, so what the title or summary says goes first.
    static func parseField(_ value: String) -> ClosedRange<Int>? {
        let numbers = TitleNormalizer.plainPunctuation(value).split(separator: "-").map {
            Int($0.trimmingCharacters(in: .whitespaces))
        }
        guard let low = numbers.first ?? nil, let high = numbers.last ?? nil, numbers.count <= 2,
              isPlausible(low, high)
        else { return nil }
        return low...high
    }

    private static let ordinal = #"(\d{1,2})(?:st|nd|rd|th)?"#
    private static let rangePatterns = [
        TextPattern(ordinal + #"[\s-]*(?:-|through|to|or)[\s-]*"# + ordinal + #"[\s-]+level\b"#),
        TextPattern(#"\b(?:levels?|tiers?)\s+(?:from\s+)?(\d{1,2})\s*(?:-|to|through)\s*(\d{1,2})\b"#),
        TextPattern(#"\bstarting at "# + ordinal + #" level and [^.]{0,60}?\breach(?:ing)? "# + ordinal + #" level"#)
    ]
    private static let singlePattern = TextPattern(
        #"\bfor\s+(?:[\w-]+\s+){0,3}"# + ordinal + #"[\s-]+level\s+(?:\w+\s+)?(?:characters|pcs|heroes)"#
    )

    private static func isPlausible(_ low: Int, _ high: Int) -> Bool {
        (1...25).contains(low) && (low...25).contains(high)
    }
}
