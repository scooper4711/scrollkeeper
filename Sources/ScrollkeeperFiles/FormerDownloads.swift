import Foundation

/// What the accounts that another one replaced had downloaded, so that the user can be offered to remove it (#185).
/// Kept in `formerDownloads.json`, the same in Scrollkeeper for Android. A file that can't be read counts as missing.
public struct FormerDownloads: Sendable {
    public static let fileName = "formerDownloads.json"

    struct Entry: Codable, Equatable {
        var source: String
        var owner: String
        var files: [DownloadedFile]
    }

    private let file: URL

    public init(directory: URL) {
        file = directory.appending(path: Self.fileName)
    }

    /// Notes what `owner` leaves behind. Each file is in one entry: the newest takes it over from an earlier one,
    /// with its present size, and keeps what the same owner left before. Returns whether any file is
    /// noted now, also of an account before that one: the next account hasn't read of those.
    @discardableResult
    public func note(_ files: [DownloadedFile], from store: String, of owner: String) throws -> Bool {
        let noted = Set(files.map(\.path))
        var entries = stored().map { Entry(source: $0.source, owner: $0.owner,
                                           files: $0.files.filter { !noted.contains($0.path) }) }
        let earlier = entries.filter { $0.source == store && $0.owner == owner }.flatMap(\.files)
        entries.removeAll { $0.source == store && $0.owner == owner }
        entries.append(Entry(source: store, owner: owner, files: files + earlier))
        try write(entries)
        return entries.contains { !$0.files.isEmpty }
    }

    /// The files to offer: of `owners`' stores, left by another owner, unchanged since, and of no use to the present
    /// library, whose downloads are or would be at `present`.
    public func offered(to owners: [String: String], present: [URL], below root: URL) -> [DownloadedFile] {
        let entries = stored().filter { entry in owners[entry.source].map { $0 != entry.owner } ?? false }
        guard !entries.isEmpty else { return [] }
        let used = PathSet(present.compactMap { DownloadedFile.path(of: $0, below: root) })
        return entries.flatMap(\.files).filter { file in
            file.staysInside && !used.overlaps(file.path) && file.isUnchanged(below: root)
        }
    }

    /// Every download there is: the present library's, at `present`, and what is noted here and still unchanged.
    public func all(with present: [URL], below root: URL) -> [DownloadedFile] {
        let noted = stored().flatMap(\.files).filter { $0.staysInside && $0.isUnchanged(below: root) }
        var seen: Set<String> = []
        return (DownloadedFile.present(of: present, below: root) + noted).filter {
            seen.insert(PathSet.key($0.path)).inserted
        }
    }

    /// Takes `files` away as any other download (`DownloadRemoval`), and a title's folder once it is empty. Returns
    /// those that are still there; the others are noted here no longer.
    public func remove(_ files: [DownloadedFile], below root: URL, by removal: DownloadRemoval) -> [DownloadedFile] {
        let left = files.filter { !$0.remove(below: root, by: removal) }
        let gone = Set(files.map(\.path)).subtracting(left.map(\.path))
        // A name that stays in the list does no harm: a file that is gone is never offered.
        try? write(stored().map { Entry(source: $0.source, owner: $0.owner,
                                        files: $0.files.filter { !gone.contains($0.path) }) })
        return left
    }

    /// Makes every file nobody's, so that nothing here says whose it was.
    public func forgetOwners() throws {
        let stores = Dictionary(grouping: stored(), by: \.source)
        try write(stores.map { Entry(source: $0, owner: LibraryOwners.nobody, files: $1.flatMap(\.files)) })
    }

    private func stored() -> [Entry] {
        (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))) ?? []
    }

    private func write(_ entries: [Entry]) throws {
        let left = entries.filter { !$0.files.isEmpty }.map { entry in
            Entry(source: entry.source, owner: entry.owner, files: entry.files.sorted { $0.path < $1.path })
        }
        if !left.isEmpty {
            try AccountRecord.write(left, to: file)
        } else if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
    }
}

/// Paths compared as the disk does: whatever their case, and however an accent is written.
private struct PathSet {
    private var paths: Set<String> = []
    private var folders: Set<String> = []

    init(_ paths: [String]) {
        for path in paths {
            let key = Self.key(path)
            self.paths.insert(key)
            folders.formUnion(Self.folders(of: key))
        }
    }

    /// True when `path` is one of the paths, holds one, or is inside one.
    func overlaps(_ path: String) -> Bool {
        let key = Self.key(path)
        return paths.contains(key) || folders.contains(key) || !paths.isDisjoint(with: Self.folders(of: key))
    }

    static func key(_ path: String) -> String {
        path.precomposedStringWithCanonicalMapping.lowercased()
    }

    private static func folders(of path: String) -> [String] {
        path.indices.filter { path[$0] == "/" }.map { String(path[..<$0]) }
    }
}
