import Foundation
import ScrollkeeperFiles
import Synchronization

/// A Trash in a temporary folder, which can be missing, as on some network drives.
final class FakeTrash: Sendable {
    private let directory = TemporaryDirectory()
    private let missing = Mutex(false)

    var isMissing: Bool {
        get { missing.withLock { $0 } }
        set { missing.withLock { $0 = newValue } }
    }

    var removal: DownloadRemoval {
        DownloadRemoval { [self] item in
            guard !isMissing else { throw CocoaError(.featureUnsupported) }
            let place = directory.url.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: item, to: place.appending(path: item.lastPathComponent))
        }
    }

    /// The text of every file in the Trash, by its path below the item that was thrown away, or its own name.
    var contents: [String: String] { directory.url.textFiles(droppingComponents: 1) }
}

extension URL {
    /// The text of every file below this folder, by its path without the first components.
    func textFiles(droppingComponents count: Int = 0) -> [String: String] {
        let paths = FileManager.default.enumerator(atPath: path)?.compactMap { $0 as? String } ?? []
        return paths.reduce(into: [:]) { files, relative in
            guard let text = try? String(contentsOf: appending(path: relative), encoding: .utf8) else { return }
            files[relative.split(separator: "/").dropFirst(count).joined(separator: "/")] = text
        }
    }
}
