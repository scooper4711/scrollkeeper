import Foundation

/// Why a download is still there after the user asked to delete it (#195).
public struct DeletionFailure: Equatable, Sendable {
    /// The name of the download, as the library shows it.
    public let name: String
    public let reason: String
    /// True when only the Trash refused it, so that deleting it for good is still a choice.
    public let canGoForGood: Bool

    init(name: String, error: Error, canGoForGood: Bool) {
        self.name = name
        self.canGoForGood = canGoForGood
        let hasNoTrash = (error as? CocoaError)?.code == .featureUnsupported
        reason = hasNoTrash ? "The disk it is on has no Trash." : error.localizedDescription
    }

    public var message: String {
        guard canGoForGood else { return "“\(name)” is still there. \(reason)" }
        return "\(reason) Deleting “\(name)” for good also deletes any files of your own in its folder, and you can't "
            + "undo it."
    }
}

extension DownloadRemoval {
    /// Deletes without a Trash.
    public static let forGood = DownloadRemoval(moveToTrash: nil)

    /// Removes the item. Returns why it is still there, or nil once it is gone.
    public func failure(removing item: URL, named name: String) -> DeletionFailure? {
        do {
            try remove(item)
            return nil
        } catch {
            return DeletionFailure(name: name, error: error, canGoForGood: usesTrash)
        }
    }
}
