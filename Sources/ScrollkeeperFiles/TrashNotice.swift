import Foundation

/// What to tell the user about an old download that went to the Trash.
public struct TrashNotice: Identifiable, Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case deleted
        /// The new download lacks this many of the old one's files.
        case replaced(missingFiles: Int)
    }

    public let id = UUID()
    public let reason: Reason
    private let name: String

    public init(name: String, reason: Reason) {
        self.name = name
        self.reason = reason
    }

    public var text: String {
        switch reason {
        case .deleted:
            "“\(name)” is in the Trash. Its space is free once you empty the Trash."
        case .replaced(missingFiles: 1):
            "The Trash has a file from your old “\(name)” that the new download doesn't have."
        case let .replaced(count):
            "The Trash has \(count) files from your old “\(name)” that the new download doesn't have."
        }
    }
}
