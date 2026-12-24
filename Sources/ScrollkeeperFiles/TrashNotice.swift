import Foundation

/// What to tell the user about an old download: that it went to the Trash, or couldn't.
public struct TrashNotice: Identifiable, Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case deleted
        case replaced(DownloadReplacement)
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
        case .replaced(.complete):
            "“\(name)” is up to date."
        case .replaced(.trashed(missingFiles: 1)):
            "The Trash has a file from your old “\(name)” that the new download doesn't have."
        case let .replaced(.trashed(count)):
            "The Trash has \(count) files from your old “\(name)” that the new download doesn't have."
        case let .replaced(.kept(oldName)):
            "Your old “\(name)” is still there, as “\(oldName)”: not all of its files could move to the new one."
        }
    }
}
