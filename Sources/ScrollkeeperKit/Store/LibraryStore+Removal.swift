import Foundation
import ScrollkeeperFiles

/// Remove Library from This Device, as before giving the device away (#185).
extension LibraryStore {
    /// Every download in the download folder that the app knows of: the library's and earlier accounts'.
    public func allDownloads() async -> [DownloadedFile] {
        let known = targets { _ in true }.map(\.localURL)
        let (former, root) = (formerDownloads, locator.root)
        return await Task.detached { former.all(with: known, below: root) }.value
    }

    /// Signs out everywhere and removes the list, the covers and the descriptions, and what `also` names. Throws when
    /// some of it is still there; asking again removes the rest.
    public func removeLibrary(_ also: AlsoRemoved) async throws {
        await waitUntilLoaded()
        for source in LibrarySource.allCases {
            if hasAccount(source) { try await signOut(from: source) }
            await stopDownloads(of: source)
        }
        do {
            let left = also.downloads ? await removeAllDownloads() : []
            // What stays is nobody's, and offered to the next account that doesn't have it.
            for source in LibrarySource.allCases { try await noteDownloads(of: source, owner: LibraryOwners.nobody) }
            try formerDownloads.forgetOwners()
            for provider in providers.values { await provider.forgetLibrary(keeping: []) }
            if also.userData { try await removeUserData() }
            try await forgetLibrary()
            try owners.removeAll()
            // Last, so that a list that can't be deleted keeps nothing else.
            try await removeTitleIndexes()
            guard left.isEmpty else { throw SignInFailure(message: LibraryOwners.libraryNotRemoved) }
        } catch {
            refreshDownloadedItems()
            throw SignInFailure(message: LibraryOwners.libraryNotRemoved)
        }
    }

    private func removeAllDownloads() async -> [DownloadedFile] {
        let files = await allDownloads()
        // What a download that was cut off left: never a book, so it doesn't go to the Trash.
        targets { _ in true }.forEach { try? FileManager.default.removeItem(at: $0.partialURL) }
        return await remove(files)
    }

    private func removeUserData() async throws {
        (snapshot.tags, snapshot.choices) = ([:], [:])
        try await persistNow { try await $0.removeUserData() }
        unreadableFiles = []
        showsUnreadableNotice = false
    }
}
