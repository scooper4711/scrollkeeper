import Foundation

/// The files with what the user entered, which no store can give back.
public enum UserDataFile: String, CaseIterable, Sendable {
    case tags = "userdata.json"
    case choices = "choices.json"
}

/// A save was refused because the stored file is there but couldn't be read (#169).
struct UnreadableFileError: Error {
    let operation: String
    let file: UserDataFile
}

/// Reads and writes the catalog as JSON files in the app's data directory.
public actor LibraryRepository {
    private let directory: URL
    /// The files `load` found but couldn't read. They are never written over, or what the user entered would be gone.
    public private(set) var unreadableFiles: Set<UserDataFile> = []

    public init(directory: URL) {
        self.directory = directory
    }

    /// The stored catalog. Files that are missing or unreadable give empty parts; `unreadableFiles` then names the
    /// user's own.
    public func load() -> CatalogSnapshot {
        CatalogSnapshot(
            entitlements: read("catalog.json") ?? [],
            metadata: read("metadata.json") ?? [:],
            tags: readUserData(.tags),
            choices: readUserData(.choices)
        )
    }

    /// When editions were last checked for an update. Empty when missing or unreadable.
    public func loadUpdateChecks() -> UpdateCheckLog {
        read("updatechecks.json") ?? UpdateCheckLog()
    }

    public func save(updateChecks: UpdateCheckLog) throws {
        try write(updateChecks, to: "updatechecks.json")
    }

    public func save(entitlements: [Entitlement]) throws {
        try write(entitlements, to: "catalog.json")
    }

    public func save(metadata: [String: ProductMetadata]) throws {
        try write(metadata, to: "metadata.json")
    }

    public func save(tags: [String: [String]]) throws {
        try write(tags, to: .tags)
    }

    public func save(choices: [String: ClassificationChoice]) throws {
        try write(choices, to: .choices)
    }

    /// Renames an unreadable file to a free name beside it, so that a new one can be written. It is never deleted.
    public func setAside(_ file: UserDataFile) throws {
        let url = directory.appending(path: file.rawValue)
        let name = url.deletingPathExtension().lastPathComponent
        let free = (1...).lazy.map { self.directory.appending(path: "\(name)-unreadable-\($0).json") }
            .first { !FileManager.default.fileExists(atPath: $0.path) }
        guard let free else { return }
        try FileManager.default.moveItem(at: url, to: free)
        unreadableFiles.remove(file)
    }

    /// Deletes what was fetched from the account: the catalog, the metadata and the update checks.
    /// The user's tags and chosen types and game systems stay.
    public func removeAccountData() throws {
        try remove(Self.accountFileNames)
    }

    /// Deletes the user's tags and chosen types and game systems, and those set aside because they couldn't be read.
    public func removeUserData() throws {
        let stored = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for file in UserDataFile.allCases {
            let aside = file.rawValue.replacing(".json", with: "-unreadable-")
            try remove(stored.filter { $0 == file.rawValue || $0.hasPrefix(aside) })
            unreadableFiles.remove(file)
        }
    }

    private func remove(_ names: [String]) throws {
        for url in names.map({ directory.appending(path: $0) }) where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private static let accountFileNames = ["catalog.json", "metadata.json", "updatechecks.json"]

    private func readUserData<Value: Decodable>(_ file: UserDataFile) -> [String: Value] {
        let stored: [String: Value]? = read(file.rawValue)
        let isThere = FileManager.default.fileExists(atPath: directory.appending(path: file.rawValue).path)
        if stored == nil, isThere {
            unreadableFiles.insert(file)
        }
        return stored ?? [:]
    }

    private func write(_ value: some Encodable, to file: UserDataFile) throws {
        guard !unreadableFiles.contains(file) else {
            throw UnreadableFileError(operation: "Saving", file: file)
        }
        try write(value, to: file.rawValue)
    }

    private func read<Value: Decodable>(_ name: String) -> Value? {
        guard let data = try? Data(contentsOf: directory.appending(path: name)) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write(_ value: some Encodable, to name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(value).write(to: directory.appending(path: name), options: .atomic)
    }
}
