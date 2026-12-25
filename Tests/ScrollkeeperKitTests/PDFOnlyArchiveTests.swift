import Foundation
@testable import ScrollkeeperFiles
@testable import ScrollkeeperKit
import Testing
import ZIPFoundation

@Suite struct PDFOnlyArchiveTests {
    private let directory = TemporaryDirectory()

    private func archive(_ files: [String: String]) throws -> URL {
        let url = directory.url.appending(path: "download.zip")
        try Fixtures.zipArchive(files: files).write(to: url)
        return url
    }

    @Test func findsThePDFsOfAZip() throws {
        let zip = try archive(["Pack/Adventure.pdf": "%PDF", "Pack/Miniature.stl": "solid", "Pack/.hidden.pdf": "x"])

        #expect(try PDFArchive.pdfPaths(in: zip, named: "Pack.zip") == ["Pack/Adventure.pdf"])
        #expect(try PDFArchive.pdfPaths(in: zip, named: "Book.PDF") == ["Book.PDF"])
        #expect(try PDFArchive.pdfPaths(in: zip, named: "Miniature.stl").isEmpty)
    }

    @Test func aDamagedZipSaysSo() throws {
        let url = directory.url.appending(path: "broken.zip")
        try Data("not a zip".utf8).write(to: url)

        #expect(throws: ArchiveError(archiveName: "Broken.zip", detail: "the archive is damaged.")) {
            try PDFArchive.pdfPaths(in: url, named: "Broken.zip")
        }
    }

    @Test func leavesOutResourceForks() {
        #expect(!PDFArchive.isKeptPDF("__MACOSX/Pack/._Adventure.pdf"))
        #expect(!PDFArchive.isKeptPDF("../Escaped.pdf"))
        #expect(PDFArchive.isKeptPDF("Pack/Adventure.Pdf"))
    }

    @Test func unpacksOnlyThePDFs() throws {
        let zip = try archive(["Pack/Adventure.pdf": "%PDF", "Pack/Miniature.stl": "solid", "Maps/Map.pdf": "%PDF"])
        let folder = directory.url.appending(path: "Pack", directoryHint: .isDirectory)

        try ArchiveExtractor.pdfsOnly.extract(zip, to: folder, removal: FakeTrash().removal)

        let files = FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String] ?? []
        #expect(Set(files) == ["Pack", "Pack/Adventure.pdf", "Maps", "Maps/Map.pdf"])
    }

    @Test func skipsAnEntryOutsideItsFolder() throws {
        let url = directory.url.appending(path: "escape.zip")
        let archive = try Archive(url: url, accessMode: .create)
        for path in ["../escaped.pdf", "Kept.pdf"] {
            let data = Data("%PDF".utf8)
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count)) { position, size in
                data.subdata(in: Data.Index(position)..<Int(position) + size)
            }
        }
        let folder = directory.url.appending(path: "inner/Pack", directoryHint: .isDirectory)

        try ArchiveExtractor.pdfsOnly.extract(url, to: folder, removal: FakeTrash().removal)

        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "Kept.pdf").path))
        #expect(!FileManager.default.fileExists(atPath: directory.url.appending(path: "inner/escaped.pdf").path))
    }
}
