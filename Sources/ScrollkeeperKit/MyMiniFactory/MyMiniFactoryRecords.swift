import Foundation

/// Keeps the user's MyMiniFactory downloads (`myminifactory.json` in the data folder): they are the MyMiniFactory
/// part of the library, since Scrollkeeper doesn't list it from MyMiniFactory.
public actor MyMiniFactoryRecords {
    static let fileName = "myminifactory.json"

    private let file: URL

    public init(directory: URL) {
        file = directory.appending(path: Self.fileName)
    }

    /// Every download kept, oldest first. Empty when the file is missing or unreadable.
    public func all() -> [MyMiniFactoryDownload] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([MyMiniFactoryDownload].self, from: data)) ?? []
    }

    /// Adds the download, replacing an earlier one of the same archive.
    public func add(_ download: MyMiniFactoryDownload) throws {
        let packageID = MyMiniFactoryMapping.packageID(for: download)
        var downloads = all().filter { MyMiniFactoryMapping.packageID(for: $0) != packageID }
        downloads.append(download)
        try save(downloads)
    }

    /// Forgets every download, as when the account is removed. The files stay where they are.
    public func removeAll() {
        try? FileManager.default.removeItem(at: file)
    }

    private func save(_ downloads: [MyMiniFactoryDownload]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try encoder.encode(downloads).write(to: file, options: .atomic)
    }
}
