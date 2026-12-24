import Foundation

/// How an old download was replaced.
public enum DownloadReplacement: Equatable, Sendable {
    case complete
    /// The Trash has this many files that the new download doesn't have.
    case trashed(missingFiles: Int)
    /// The old download is still beside the new one, under this name: it could neither be trashed nor merged.
    case kept(name: String)
}

/// Takes old downloads away. On a Mac they go to the Trash: the user may have put a file into an unpacked folder, or
/// written notes into a PDF (#187).
public struct DownloadRemoval: Sendable {
    /// Moves an item to the Trash, or throws and leaves it where it is, as on a disk without one. Nil where only
    /// the app itself can put files among its downloads: there they are removed for good.
    private let moveToTrash: (@Sendable (URL) throws -> Void)?

    public var usesTrash: Bool { moveToTrash != nil }

    public init(moveToTrash: (@Sendable (URL) throws -> Void)?) {
        self.moveToTrash = moveToTrash
    }

    #if os(macOS)
    /// Not a default anywhere: a test that forgot its own would move real files.
    public static let system = DownloadRemoval { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    #else
    /// The app offers no other folder here, and its own isn't shown in Files.
    public static let system = DownloadRemoval(moveToTrash: nil)
    #endif

    /// Throws, with everything still there, when the item can't go to the Trash.
    public func remove(_ item: URL) throws {
        guard FileManager.default.fileExists(atPath: item.path) else { return }
        try moveToTrash.map { try $0(item) } ?? FileManager.default.removeItem(at: item)
    }

    /// Puts `new` in the place of `old`.
    ///
    /// The old download steps aside under a name the user can see, and goes to the Trash once the new one is in
    /// place. So when a step fails, both are still there. Without a Trash, the files `new` doesn't have move into it.
    @discardableResult
    public func replace(_ old: URL, with new: URL) throws -> DownloadReplacement {
        guard usesTrash, FileManager.default.fileExists(atPath: old.path) else {
            try? FileManager.default.removeItem(at: old)
            try FileManager.default.moveItem(at: new, to: old)
            return .complete
        }
        let aside = Self.freeName(beside: old)
        try FileManager.default.moveItem(at: old, to: aside)
        do {
            try FileManager.default.moveItem(at: new, to: old)
        } catch {
            try? FileManager.default.moveItem(at: aside, to: old)
            throw error
        }
        let missing = Self.files(under: aside).subtracting(Self.files(under: old))
        if (try? remove(aside)) != nil {
            return missing.isEmpty ? .complete : .trashed(missingFiles: missing.count)
        }
        // A file that can't move keeps the whole old download beside the new one.
        guard (try? Self.move(missing, from: aside, to: old)) != nil else {
            return .kept(name: aside.lastPathComponent)
        }
        try? FileManager.default.removeItem(at: aside)
        return .complete
    }

    /// "Book (old)", or "Book (old 2)" when an earlier one is still there.
    private static func freeName(beside item: URL) -> URL {
        let suffix = item.hasDirectoryPath || item.pathExtension.isEmpty ? "" : "." + item.pathExtension
        let name = item.lastPathComponent.dropLast(suffix.count)
        let folder = item.deletingLastPathComponent()
        var candidate = folder.appending(path: "\(name) (old)\(suffix)")
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appending(path: "\(name) (old \(number))\(suffix)")
            number += 1
        }
        return candidate
    }

    /// The paths of the files below `folder`, without those macOS writes for itself. Empty for a file.
    private static func files(under folder: URL) -> Set<String> {
        guard let entries = FileManager.default.enumerator(atPath: folder.path) else { return [] }
        var files: Set<String> = []
        while let path = entries.nextObject() as? String {
            let name = (path as NSString).lastPathComponent
            let isFolder = entries.fileAttributes?[.type] as? FileAttributeType == .typeDirectory
            if !isFolder, name != ".DS_Store", !name.hasPrefix("._") {
                files.insert(path)
            }
        }
        return files
    }

    private static func move(_ paths: Set<String>, from source: URL, to destination: URL) throws {
        for path in paths {
            let target = destination.appending(path: path)
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try FileManager.default.moveItem(at: source.appending(path: path), to: target)
        }
    }
}
