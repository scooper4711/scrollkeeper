import Foundation
import ScrollkeeperFiles
import ZIPFoundation

public struct ArchiveError: Error, Equatable, LocalizedError {
    public let archiveName: String
    public let detail: String

    public var errorDescription: String? {
        "Unpacking \(archiveName) failed: \(detail)"
    }
}

/// Unpacks zip archives.
public struct ArchiveExtractor: Sendable {
    /// Which entries to unpack, by their path in the archive; nil for all of them.
    private let keeps: (@Sendable (String) -> Bool)?

    public init() {
        keeps = nil
    }

    private init(keeping keeps: @escaping @Sendable (String) -> Bool) {
        self.keeps = keeps
    }

    /// Unpacks only the PDFs, as for a MyMiniFactory download, whose zips hold miniatures beside them.
    public static let pdfsOnly = ArchiveExtractor(keeping: PDFArchive.isKeptPDF)

    /// Unpacks `archive` into `directory`, replacing it. The directory only appears once the
    /// whole archive has been unpacked. Paizo prefixes file names with an upload identifier
    /// (`beb8a193-…-PZO15223E.pdf`); the prefix is removed. Returns what `DownloadRemoval.replace` does.
    @discardableResult
    public func extract(_ archive: URL, to directory: URL, removal: DownloadRemoval) throws -> DownloadReplacement {
        let staging = directory.deletingLastPathComponent()
            .appending(path: "." + directory.lastPathComponent + ".unpacking", directoryHint: .isDirectory)
        _ = try? FileManager.default.removeItem(at: staging)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            try unzip(archive, to: staging)
            tidy(staging)
            return try removal.replace(directory, with: staging)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw error
        }
    }

    private func unzip(_ archive: URL, to directory: URL) throws {
        do {
            if let keeps {
                try unzipEntries(of: archive, to: directory, keeping: keeps)
            } else {
                try FileManager.default.unzipItem(at: archive, to: directory)
            }
        } catch {
            throw ArchiveError(archiveName: archive.lastPathComponent, detail: Self.describe(error))
        }
    }

    /// Unpacks the files `keeps` accepts. An entry whose path would leave `directory` (`../`) is skipped, as
    /// `unzipItem` refuses it.
    private func unzipEntries(
        of archiveURL: URL, to directory: URL, keeping keeps: @Sendable (String) -> Bool
    ) throws {
        let archive = try Archive(url: archiveURL, accessMode: .read)
        let root = directory.standardizedFileURL.path + "/"
        for entry in archive where entry.type == .file && keeps(entry.path) {
            let destination = directory.appending(path: entry.path).standardizedFileURL
            guard destination.path.hasPrefix(root) else { continue }
            _ = try archive.extract(entry, to: destination)
        }
    }

    private static func describe(_ error: Error) -> String {
        error is Archive.ArchiveError ? "the archive is damaged." : error.localizedDescription
    }

    /// Removes the resource-fork folder some archives made on a Mac carry, and the upload prefixes.
    private func tidy(_ directory: URL) {
        try? FileManager.default.removeItem(at: directory.appending(path: "__MACOSX"))
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        let files = enumerator?.compactMap { $0 as? URL } ?? []
        for file in files {
            let name = file.lastPathComponent
            let tidyName = Self.uploadPrefix.removingMatches(in: name)
            let renamed = file.deletingLastPathComponent().appending(path: tidyName)
            if tidyName != name, !tidyName.isEmpty, !FileManager.default.fileExists(atPath: renamed.path) {
                try? FileManager.default.moveItem(at: file, to: renamed)
            }
        }
    }

    private static let uploadPrefix = TextPattern(#"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}-"#)
}
