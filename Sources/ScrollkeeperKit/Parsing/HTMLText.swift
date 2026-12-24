import Foundation
import ScrollkeeperFiles

/// Plain text from a product description written in HTML: tags dropped, entities read, blank space tidied.
enum HTMLText {
    static func plain(_ html: String) -> String {
        let broken = lineBreak.replacingMatches(in: html, with: "\n")
        let untagged = tag.removingMatches(in: broken)
        let decoded = entities.reduce(untagged) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
        let lines = decoded.components(separatedBy: "\n").map { line in
            spaces.replacingMatches(in: line, with: " ").trimmingCharacters(in: .whitespaces)
        }
        return blankLines.replacingMatches(in: lines.joined(separator: "\n"), with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let lineBreak = TextPattern(#"<br\s*/?>|</p>|</div>|</li>|</h\d>"#)
    private static let tag = TextPattern(#"<[^>]*>"#)
    private static let spaces = TextPattern(#"[ \t ]+"#)
    private static let blankLines = TextPattern(#"\n{3,}"#)
    /// `&amp;` last, so that `&amp;lt;` becomes `&lt;` and not `<`.
    private static let entities: KeyValuePairs<String, String> = [
        "&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&rsquo;": "\u{2019}",
        "&lsquo;": "\u{2018}", "&ldquo;": "\u{201C}", "&rdquo;": "\u{201D}", "&ndash;": "\u{2013}",
        "&mdash;": "\u{2014}", "&hellip;": "\u{2026}", "&amp;": "&"
    ]
}
