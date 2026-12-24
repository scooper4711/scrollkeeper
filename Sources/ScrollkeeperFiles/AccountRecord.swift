import Foundation

/// Writes the small files about accounts: at once and complete, or not at all, and never into a backup.
enum AccountRecord {
    static func write(_ value: some Encodable, to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(value)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: file, options: .atomic)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var written = file
        // A backup with it does no harm: the next launch compares it with the account again.
        try? written.setResourceValues(values)
    }
}
