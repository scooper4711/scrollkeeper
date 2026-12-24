import Foundation

/// A case-insensitive regular expression with string-based helpers.
public struct TextPattern: Sendable {
    private let regex: NSRegularExpression

    public init(_ pattern: String) {
        // Patterns are constants; an invalid one matches nothing.
        regex = (try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])) ?? NSRegularExpression()
    }

    public func matches(_ text: String) -> Bool {
        regex.firstMatch(in: text, range: fullRange(of: text)) != nil
    }

    /// The whole match followed by its capture groups, or an empty array when there is no match.
    public func captures(in text: String) -> [String] {
        guard let match = regex.firstMatch(in: text, range: fullRange(of: text)) else { return [] }
        return (0..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }

    public func removingMatches(in text: String) -> String {
        replacingMatches(in: text, with: "")
    }

    /// Replaces every match with `replacement`, taken literally.
    public func replacingMatches(in text: String, with replacement: String) -> String {
        let template = NSRegularExpression.escapedTemplate(for: replacement)
        return regex.stringByReplacingMatches(in: text, range: fullRange(of: text), withTemplate: template)
    }

    private func fullRange(of text: String) -> NSRange {
        NSRange(text.startIndex..., in: text)
    }
}
