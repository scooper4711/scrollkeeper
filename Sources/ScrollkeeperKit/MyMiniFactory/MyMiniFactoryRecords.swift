import Foundation

/// Keeps the user's MyMiniFactory downloads (`myminifactory.json` in the data folder): they are the MyMiniFactory
/// part of the library, since Scrollkeeper doesn't list it from MyMiniFactory.
public actor MyMiniFactoryRecords {
    static let fileName = "myminifactory.json"

    private let file: URL

    public init(directory: URL) {
        file = directory.appending(path: Self.fileName)
    }

    /// Every download kept, oldest first; empty when none has been. The file is the only list of them (MyMiniFactory
    /// can't be asked), so one that is there but can't be read throws `recordsUnreadable` instead of counting as
    /// empty: a sync would otherwise drop every MyMiniFactory title, and the next download write over the rest.
    public func all() throws -> [MyMiniFactoryDownload] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: file),
              let downloads = try? decoder.decode([MyMiniFactoryDownload].self, from: data)
        else { throw MyMiniFactoryError.recordsUnreadable }
        return downloads
    }

    /// Adds the download, replacing an earlier one of the same archive. Throws, writing nothing, when the kept
    /// downloads can't be read.
    public func add(_ download: MyMiniFactoryDownload) throws {
        let packageID = MyMiniFactoryMapping.packageID(for: download)
        var downloads = try all().filter { MyMiniFactoryMapping.packageID(for: $0) != packageID }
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
