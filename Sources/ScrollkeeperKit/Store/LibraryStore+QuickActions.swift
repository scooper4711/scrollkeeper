import Foundation

/// What can be done with a title at a glance, without opening its details.
public struct TitleActions: Equatable, Sendable {
    /// The copy on disk to open, when there is one.
    public var open: DownloadTarget?
    /// The edition to download: the preferred one when nothing is on disk, or the copy on disk
    /// that Paizo has updated since.
    public var download: DownloadTarget?
    /// True when `download` replaces an out-of-date copy.
    public var isUpdate = false
    /// The store to sign in to before the title can be downloaded; nil when it can be, or is on disk.
    public var signIn: LibrarySource?

    /// True when there is nothing to press.
    public var isEmpty: Bool { open == nil && download == nil }

    public init() {}
}

extension Edition {
    /// Lower is preferred when one edition has to be picked for the user: the single file over
    /// the chapters, a PDF over an ePub, full quality over lite.
    var downloadPreference: Int {
        switch kind {
        case .singleFile: 0
        case .filePerChapter: 2
        case .liteSingleFile: 3
        case .liteFilePerChapter: 4
        case .epub: 6
        case .other: entitlement.fileExtension == "pdf" ? 1 : 5
        }
    }

    /// Between equally good editions from two stores, paizo.com's comes first (`LibrarySource` order).
    var storePreference: Int { LibrarySource.allCases.firstIndex(of: entitlement.source) ?? 0 }

    /// False for editions that cannot be fetched with one click: those Paizo has attached no file
    /// to, and asset packs, which ask where to be saved.
    var isQuickDownloadable: Bool { entitlement.hasFile && !isSavedElsewhere }
}

extension LibraryStore {
    /// The quick actions for a title: what to open, and what to download or update.
    public func quickActions(for item: LibraryTitle) -> TitleActions {
        let editions = item.editions
            .filter(\.isQuickDownloadable)
            .sorted { ($0.downloadPreference, $0.storePreference) < ($1.downloadPreference, $1.storePreference) }
        let targets = editions.map { locator.target(for: $0, in: item) }
        let onDisk = targets.filter(locator.isDownloaded)
        var actions = TitleActions()
        actions.open = onDisk.first
        if let outdated = onDisk.first(where: { locator.isOutdated($0) && canDownload($0) }) {
            actions.download = outdated
            actions.isUpdate = true
        } else if onDisk.isEmpty {
            actions.download = targets.first(where: canDownload)
            actions.signIn = actions.download == nil ? targets.first?.remote.source : nil
        }
        return actions
    }

    /// What opening a download opens: the file itself, the book when an unpacked archive holds one
    /// beside its maps or posters, or else the folder of the unpacked files.
    public func openableURL(for target: DownloadTarget) -> URL {
        let files = locator.files(in: target)
        if files.count == 1 { return files[0] }
        let books = files.filter { !FileLocator.isExtra($0) }
        return books.count == 1 ? books[0] : target.localURL
    }
}
