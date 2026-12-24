import Foundation
import ScrollkeeperFiles

/// A file that can be downloaded, and where it lives on disk once it has been.
///
/// For a PDF edition a zip archive is only the means of delivery: it is unpacked into a folder
/// and then removed, so for such an archive `localURL` is that folder.
public struct DownloadTarget: Sendable, Hashable, Identifiable {
    public let itemID: String
    public let remote: RemoteFile
    public let localURL: URL
    public let isArchive: Bool
    /// When Paizo last updated the file, where its library says so.
    public var remoteUpdated: Date?
    /// Whether the file goes to a place the user chose in a save panel, outside the library folder.
    public var isSavedElsewhere = false

    public var id: String { localURL.path }

    /// Where the download is kept until it is complete: beside where it will live, or in the temporary folder
    /// for a file saved elsewhere. The App Sandbox lets the app write the one file the user chose in the save
    /// panel, and nothing else in its folder.
    public var partialURL: URL {
        let name = localURL.lastPathComponent + "." + FileLocator.partialExtension
        guard isSavedElsewhere else { return localURL.deletingLastPathComponent().appending(path: name) }
        return FileManager.default.temporaryDirectory.appending(path: "Exports/" + name)
    }

    public static func == (lhs: DownloadTarget, rhs: DownloadTarget) -> Bool { lhs.id == rhs.id }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// Decides where downloaded files are kept: `<root>/<title>/<edition>.<ext>`, or
/// `<root>/<title>/<edition>/` for the contents of an archive.
///
/// Paths are derived from entitlement data only, so a file counts as downloaded when it exists.
public struct FileLocator: Sendable {
    static let partialExtension = "download"

    public let root: URL
    /// Tells a file that comes with the book. The tests put one here that counts.
    var isExtra: @Sendable (URL) -> Bool = { FileLocator.isExtra($0) }

    public init(root: URL) {
        self.root = root
    }

    public func folder(for item: LibraryTitle) -> URL {
        root.appending(path: FileNameSanitizer.sanitize(item.title), directoryHint: .isDirectory)
    }

    public func target(for edition: Edition, in item: LibraryTitle) -> DownloadTarget {
        let name = baseName(for: edition, in: item)
        let localURL = edition.isUnpackedArchive
            ? folder(for: item).appending(path: name, directoryHint: .isDirectory)
            : folder(for: item).appending(path: suggestedFileName(for: edition, in: item))
        return DownloadTarget(
            itemID: item.id,
            remote: RemoteFile(entitlement: edition.entitlement),
            localURL: localURL,
            isArchive: edition.isUnpackedArchive,
            remoteUpdated: edition.entitlement.dateUpdated
        )
    }

    /// A download that goes to a place the user chose and is not kept in the library folder.
    public func exportTarget(for edition: Edition, in item: LibraryTitle, destination: URL) -> DownloadTarget {
        DownloadTarget(
            itemID: item.id,
            remote: RemoteFile(entitlement: edition.entitlement),
            localURL: destination,
            isArchive: false,
            isSavedElsewhere: true
        )
    }

    /// The file name offered when the user is asked where to save an edition.
    public func suggestedFileName(for edition: Edition, in item: LibraryTitle) -> String {
        let fileExtension = edition.entitlement.fileExtension
        let name = baseName(for: edition, in: item)
        return fileExtension.isEmpty ? name : name + "." + fileExtension
    }

    public func isDownloaded(_ target: DownloadTarget) -> Bool {
        let file = target.localURL
        return target.isArchive ? hasFile(under: file) : FileManager.default.fileExists(atPath: file.path)
    }

    /// When the download was made: the creation date of the file, or of an archive's folder.
    public func downloadDate(of target: DownloadTarget) -> Date? {
        guard isDownloaded(target) else { return nil }
        // A URL remembers the values it has read; ask afresh, since the file may have been replaced.
        var fresh = target.localURL
        fresh.removeAllCachedResourceValues()
        return try? fresh.resourceValues(forKeys: [.creationDateKey]).creationDate
    }

    /// True when Paizo has updated the file since it was downloaded. Without an update date from
    /// Paizo, which most older files lack, a download is never considered out of date.
    public func isOutdated(_ target: DownloadTarget) -> Bool {
        guard let updated = target.remoteUpdated, let downloaded = downloadDate(of: target) else { return false }
        return updated > downloaded
    }

    /// The titles among `items` with a download that Paizo has since updated.
    public func outdatedItemIDs(among items: [LibraryTitle]) -> Set<String> {
        let outdated = items.filter { item in item.editions.contains { isOutdated(target(for: $0, in: item)) } }
        return Set(outdated.map(\.id))
    }

    /// The downloaded file, or the unpacked files of an archive in name order. Empty when not downloaded.
    public func files(in target: DownloadTarget) -> [URL] {
        guard isDownloaded(target) else { return [] }
        return target.isArchive ? sortedFiles(under: target.localURL) : [target.localURL]
    }

    /// Every finished file of the title, including the contents of unpacked archives.
    public func localFiles(for item: LibraryTitle) -> [URL] {
        sortedFiles(under: folder(for: item))
    }

    /// The titles that have at least one finished file, found with a single listing of the root.
    public func downloadedItemIDs(among items: [LibraryTitle]) -> Set<String> {
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        let existing = Set(folders)
        let candidates = items.filter { existing.contains(FileNameSanitizer.sanitize($0.title)) }
        return Set(candidates.filter { hasFile(under: folder(for: $0)) }.map(\.id))
    }

    /// Whether there is any finished file. It stops at the first and sorts nothing, since a refresh of the list asks
    /// this about every downloaded title.
    private func hasFile(under directory: URL) -> Bool {
        entries(under: directory)?.contains { finishedFile($0) != nil } ?? false
    }

    /// The finished files, extras last. Each name is worked out once, not at every comparison.
    private func sortedFiles(under directory: URL) -> [URL] {
        let files = entries(under: directory)?.compactMap(finishedFile) ?? []
        return files.map { (url: $0, isExtra: isExtra($0), path: $0.path) }.sorted { first, second in
            guard first.isExtra == second.isExtra else { return second.isExtra }
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }.map(\.url)
    }

    private func entries(under directory: URL) -> FileManager.DirectoryEnumerator? {
        FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey],
                                       options: [.skipsHiddenFiles])
    }

    /// The entry when it is a regular file, and not a download still in progress.
    private func finishedFile(_ entry: Any) -> URL? {
        guard let url = entry as? URL, url.pathExtension != Self.partialExtension else { return nil }
        return (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true ? url : nil
    }

    /// True for a file that comes with the book rather than being it: its interactive maps, poster or
    /// handouts. Those come last, so the book is what opens first.
    public static func isExtra(_ file: URL) -> Bool {
        extraFile.matches(file.deletingPathExtension().lastPathComponent)
    }

    private static let extraFile = TextPattern(#"\bmaps?\b|poster|handouts?|\bpawns?\b|\btokens?\b"#)

    /// Entitlements of one title can share a name; those get part of their identifier appended. A Paizo edition is
    /// compared with Paizo's only, so a copy bought from another store never moves a file already downloaded. That
    /// copy always carries its store's name ("Player Core (DriveThruRPG)"), so its name doesn't change when Paizo
    /// lists a namesake later, and its identifier too when one store has two of the name.
    private func baseName(for edition: Edition, in item: LibraryTitle) -> String {
        let entitlement = edition.entitlement
        let name = entitlement.displayName
        let sameStore = item.editions.map(\.entitlement)
            .filter { $0.displayName == name && $0.source == entitlement.source }
        let unique: String
        if entitlement.source == .paizo {
            unique = sameStore.count > 1 ? "\(name) (\(entitlement.packageID.prefix(8)))" : name
        } else if sameStore.count > 1 {
            unique = "\(name) (\(entitlement.source.label) \(entitlement.packageID.suffix(8)))"
        } else {
            unique = "\(name) (\(entitlement.source.label))"
        }
        return FileNameSanitizer.sanitize(unique)
    }
}
