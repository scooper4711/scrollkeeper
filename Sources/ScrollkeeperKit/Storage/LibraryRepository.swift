import Foundation

/// Reads and writes the catalog as JSON files in the app's data directory.
public actor LibraryRepository {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// The stored catalog. Files that are missing or unreadable give empty parts.
    public func load() -> CatalogSnapshot {
        CatalogSnapshot(
            entitlements: read("catalog.json") ?? [],
            metadata: read("metadata.json") ?? [:],
            tags: read("userdata.json") ?? [:],
            choices: read("choices.json") ?? [:]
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
        try write(tags, to: "userdata.json")
    }

    public func save(choices: [String: ClassificationChoice]) throws {
        try write(choices, to: "choices.json")
    }

    /// Deletes what was fetched from the account: the catalog, the metadata and the update checks.
    /// The user's tags and chosen types and game systems stay.
    public func removeAccountData() throws {
        for name in Self.accountFileNames {
            let url = directory.appending(path: name)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
    }

    private static let accountFileNames = ["catalog.json", "metadata.json", "updatechecks.json"]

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
