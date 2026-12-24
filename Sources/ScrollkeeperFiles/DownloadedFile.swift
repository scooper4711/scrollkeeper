import Foundation

/// A download below the download folder: a file, or the folder of an unpacked archive.
public struct DownloadedFile: Codable, Hashable, Sendable {
    /// Relative to the download folder: `Title/Edition.pdf`.
    public let path: String
    /// In bytes; for an unpacked archive, the total of its files.
    public let size: Int

    public init(path: String, size: Int) {
        self.path = path
        self.size = size
    }

    /// Those of `items` that are there and below `root`, with their present size.
    public static func present(of items: [URL], below root: URL) -> [DownloadedFile] {
        items.compactMap { item in
            guard let path = path(of: item, below: root) else { return nil }
            let size = size(of: item)
            return size > 0 ? DownloadedFile(path: path, size: size) : nil
        }
    }

    /// The path of `item` relative to `root`; nil when it isn't below it.
    static func path(of item: URL, below root: URL) -> String? {
        let base = root.standardizedFileURL.path + "/"
        let path = item.standardizedFileURL.path
        return path.hasPrefix(base) && path.count > base.count ? String(path.dropFirst(base.count)) : nil
    }

    /// True when the path names something below the download folder, whatever a stored file says.
    var staysInside: Bool {
        !path.split(separator: "/", omittingEmptySubsequences: false).contains { ["", ".", ".."].contains($0) }
    }

    /// True while the file is there as it was noted. One the user has changed is theirs now.
    func isUnchanged(below root: URL) -> Bool {
        size > 0 && Self.size(of: root.appending(path: path)) == size
    }

    /// False when it is still there.
    func remove(below root: URL, by removal: DownloadRemoval) -> Bool {
        guard staysInside else { return false }
        let item = root.appending(path: path)
        guard (try? removal.remove(item)) != nil else { return false }
        if path.contains("/") { Self.removeIfEmpty(item.deletingLastPathComponent()) }
        return true
    }

    /// `rmdir` refuses a folder with anything in it, such as a file of the user's. Finder's own `.DS_Store` doesn't
    /// count when it is alone.
    private static func removeIfEmpty(_ folder: URL) {
        let left = try? FileManager.default.contentsOfDirectory(atPath: folder.path)
        if left == [".DS_Store"] {
            try? FileManager.default.removeItem(at: folder.appending(path: ".DS_Store"))
        }
        rmdir(folder.path)
    }

    /// The size of a file, or of all visible files in a folder; 0 when there is none.
    private static func size(of item: URL) -> Int {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        // A URL remembers what it has read.
        var fresh = item
        fresh.removeAllCachedResourceValues()
        guard let values = try? fresh.resourceValues(forKeys: keys) else { return 0 }
        guard values.isRegularFile != true else { return values.fileSize ?? 0 }
        let files = FileManager.default.enumerator(
            at: fresh, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]
        )
        return files?.reduce(into: 0) { total, entry in
            let file = try? (entry as? URL)?.resourceValues(forKeys: keys)
            total += file?.isRegularFile == true ? file?.fileSize ?? 0 : 0
        } ?? 0
    }
}

extension [DownloadedFile] {
    /// "214 downloads (19.0 GB)", as Scrollkeeper for Android says it.
    public var summary: String {
        let bytes = Int64(reduce(0) { $0 + $1.size }).formatted(.byteCount(style: .file))
        return "\(count) \(count == 1 ? "download" : "downloads") (\(bytes))"
    }
}
