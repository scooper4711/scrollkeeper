import Foundation

/// One file the user downloaded from MyMiniFactory in Scrollkeeper's browser, and the PDFs kept of it.
///
/// Scrollkeeper never lists the MyMiniFactory library itself: its MyMiniFactory titles are what the user downloaded.
public struct MyMiniFactoryDownload: Codable, Sendable, Equatable {
    /// MyMiniFactory's number of the item; empty when the download's address didn't give one.
    public var objectID: String
    /// The number of the archive within the item; empty for older items, which have one archive.
    public var archiveID: String
    /// The name the file was downloaded as: `Creep Season Adventure Pack 2.zip`, or a PDF's own name.
    public var fileName: String
    /// The PDFs in the file, as paths inside the zip; the file's own name for a PDF.
    public var pdfPaths: [String]
    public var dateAdded: Date

    public init(link: MyMiniFactoryLink?, fileName: String, pdfPaths: [String], dateAdded: Date) {
        objectID = link?.objectID ?? ""
        archiveID = link?.archiveID ?? ""
        self.fileName = fileName
        self.pdfPaths = pdfPaths
        self.dateAdded = dateAdded
    }

    /// Reads a kept download. Fields added later take a default, so a file written by an older version still reads.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fileName = try container.decode(String.self, forKey: .fileName)
        objectID = try container.decodeIfPresent(String.self, forKey: .objectID) ?? ""
        archiveID = try container.decodeIfPresent(String.self, forKey: .archiveID) ?? ""
        pdfPaths = try container.decodeIfPresent([String].self, forKey: .pdfPaths) ?? []
        dateAdded = try container.decodeIfPresent(Date.self, forKey: .dateAdded) ?? .distantPast
    }

    /// True when the download is a zip, which is unpacked; false for a PDF downloaded as it is.
    public var isArchive: Bool { (fileName as NSString).pathExtension.lowercased() == "zip" }
}

/// What a MyMiniFactory download address says: `https://www.myminifactory.com/download/<object>?archive_id=<archive>`.
public struct MyMiniFactoryLink: Sendable, Equatable {
    public var objectID: String
    public var archiveID: String

    public init(objectID: String, archiveID: String = "") {
        self.objectID = objectID
        self.archiveID = archiveID
    }

    /// Reads a MyMiniFactory download address; nil for any other.
    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased(), Self.hosts.contains(host)
        else { return nil }
        let parts = components.path.split(separator: "/").map(String.init)
        guard parts.count == 2, parts[0] == "download", Self.isNumber(parts[1]) else { return nil }
        let archive = components.queryItems?.first { $0.name == "archive_id" }?.value ?? ""
        self.init(objectID: parts[1], archiveID: Self.isNumber(archive) ? archive : "")
    }

    /// The address the file is downloaded from, for the entitlement's file path.
    public var address: String {
        let base = "https://www.myminifactory.com/download/\(objectID)"
        return archiveID.isEmpty ? base : base + "?archive_id=\(archiveID)"
    }

    /// The address a browser download is filed by: its own request's when that is a MyMiniFactory download address,
    /// else the one remembered from the navigation that led to it (a download redirected to a CDN), else none, so
    /// it is known by its file name. The remembered one is used once: the browser forgets it after this.
    public static func filingAddress(own: URL?, remembered: URL?) -> URL? {
        [own, remembered].compactMap { $0 }.first { MyMiniFactoryLink(url: $0) != nil }
    }

    private static let hosts: Set<String> = ["www.myminifactory.com", "myminifactory.com"]

    private static func isNumber(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy(\.isASCII) && text.allSatisfy(\.isNumber)
    }
}
