import Foundation
import ScrollkeeperFiles
import ZIPFoundation

/// Finds the PDFs a MyMiniFactory download holds.
enum PDFArchive {
    /// The paths of the PDFs in a zip, or the file's own name for a PDF; empty for anything else. Throws when a zip
    /// can't be read.
    static func pdfPaths(in file: URL, named fileName: String) throws -> [String] {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "pdf":
            return [fileName]
        case "zip":
            return try entries(of: file, named: fileName).filter(isKeptPDF)
        default:
            return []
        }
    }

    /// True for a PDF worth keeping: not one of the resource forks a Mac adds to its archives, nor one whose path
    /// leaves its folder (`../`), which the extractor skips.
    static func isKeptPDF(_ path: String) -> Bool {
        let parts = path.split(separator: "/")
        guard let last = parts.last, !last.hasPrefix("."), !parts.contains("__MACOSX"), !parts.contains("..")
        else { return false }
        return (path as NSString).pathExtension.lowercased() == "pdf"
    }

    private static func entries(of file: URL, named fileName: String) throws -> [String] {
        do {
            let archive = try Archive(url: file, accessMode: .read)
            return archive.filter { $0.type == .file }.map(\.path)
        } catch {
            throw ArchiveError(archiveName: fileName, detail: "the archive is damaged.")
        }
    }
}

extension ArchiveExtractor {
    /// Unpacks only the PDFs, as for a MyMiniFactory download, whose zips hold miniatures beside them.
    public static let pdfsOnly = ArchiveExtractor(keeping: PDFArchive.isKeptPDF)
}
