import Foundation
import ScrollkeeperFiles

extension LibraryStore {
    public func isDownloaded(_ target: DownloadTarget) -> Bool {
        locator.isDownloaded(target)
    }

    /// True when Paizo has updated the file since this copy was downloaded.
    public func isOutdated(_ target: DownloadTarget) -> Bool {
        locator.isOutdated(target)
    }

    /// The downloaded file, or the unpacked files of an archive. Empty when not downloaded.
    public func files(in target: DownloadTarget) -> [URL] {
        locator.files(in: target)
    }

    /// At most this many downloads run at once, to go easy on the stores' servers; the rest wait. Each source may
    /// allow fewer of its own (`LibraryProvider.maximumConcurrentDownloads`).
    nonisolated public static let maximumConcurrentDownloads = 5

    /// The downloads that are running, waiting or have failed, oldest first.
    public var downloadJobs: [DownloadJob] {
        downloadOrder.compactMap { target in
            downloads[target.id].map { DownloadJob(target: target, state: $0) }
        }
    }

    /// False while signed out of the file's store. The free titles need no account.
    public func canDownload(_ target: DownloadTarget) -> Bool {
        target.remote.isPublic || account(for: target.remote.source) != .signedOut
    }

    /// Downloads the file unless it is already on its way. When five downloads are running, or as many of its
    /// source's as the source allows, it waits for its turn. The zip of a PDF edition is unpacked into its
    /// folder and then removed.
    public func download(_ target: DownloadTarget) {
        noteUserRequest()
        enqueue(target)
    }

    private func enqueue(_ target: DownloadTarget) {
        if downloads[target.id]?.isPending == true {
            return
        }
        downloadOrder.removeAll { $0.id == target.id }
        downloadOrder.append(target)
        if canStart(target) {
            start(target)
        } else {
            downloads[target.id] = .waiting
        }
        refreshPendingCount()
    }

    /// Tries a failed or interrupted download again.
    public func retryDownload(_ target: DownloadTarget) {
        if let state = downloads[target.id], !state.isPending {
            download(target)
        }
    }

    /// Continues the downloads that were cut off. Called when the app comes back to the front.
    public func resumeInterruptedDownloads() {
        for job in downloadJobs where job.state == .interrupted {
            enqueue(job.target)
        }
    }

    /// True for the errors of a connection that dropped, as opposed to a refusal by the server.
    /// Putting an iPad app in the background ends its connections in just this way.
    static func isInterruption(_ error: Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        return interruptionCodes.contains(code)
    }

    private static let interruptionCodes: Set<URLError.Code> = [
        .networkConnectionLost, .notConnectedToInternet, .timedOut, .cannotConnectToHost, .cannotFindHost,
        .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff, .callIsActive, .backgroundSessionWasDisconnected
    ]

    /// Stops a running download, or takes a waiting one out of the line.
    public func cancelDownload(_ target: DownloadTarget) {
        if let task = downloadTasks[target.id] {
            task.cancel()
        } else {
            forget(target)
        }
    }

    public func cancelAllDownloads() {
        for job in downloadJobs where job.state.isPending {
            cancelDownload(job.target)
        }
    }

    /// Clears a failed download from the list.
    public func dismissDownload(_ target: DownloadTarget) {
        if downloads[target.id]?.isPending != true {
            forget(target)
        }
    }

    private func start(_ target: DownloadTarget) {
        downloads[target.id] = .inProgress(0)
        downloadTasks[target.id] = Task { [weak self] in
            await self?.performDownload(target)
        }
    }

    private func startNextWaiting() {
        if let next = downloadOrder.first(where: { downloads[$0.id] == .waiting && canStart($0) }) {
            start(next)
        }
    }

    /// True when neither the overall limit nor that of the target's source has been reached.
    private func canStart(_ target: DownloadTarget) -> Bool {
        guard downloadTasks.count < Self.maximumConcurrentDownloads else { return false }
        let source = target.remote.source
        let limit = providers[source]?.maximumConcurrentDownloads ?? Self.maximumConcurrentDownloads
        let running = downloadOrder.filter { downloadTasks[$0.id] != nil && $0.remote.source == source }
        return running.count < limit
    }

    private func forget(_ target: DownloadTarget) {
        downloads[target.id] = nil
        downloadOrder.removeAll { $0.id == target.id }
        refreshPendingCount()
    }

    private func refreshPendingCount() {
        let count = downloads.values.filter(\.isPending).count
        if count != pendingDownloadCount {
            pendingDownloadCount = count
        }
    }

    /// Downloads an edition to a place the user chose. The app keeps no copy of it.
    @discardableResult
    public func export(_ edition: Edition, of item: LibraryTitle, to destination: URL) -> DownloadTarget {
        let target = locator.exportTarget(for: edition, in: item, destination: destination)
        download(target)
        return target
    }

    /// False in the demo and on an iPad, where a deleted download is gone for good.
    public var deletesToTrash: Bool { environment.removal.usesTrash }

    /// Moves a downloaded file, or the unpacked folder of an archive, to the Trash. Where it can't go there, nothing
    /// happens until the user agrees to delete it for good.
    public func deleteDownload(_ target: DownloadTarget) {
        do {
            try environment.removal.remove(target.localURL)
        } catch {
            downloadToDeleteForGood = target
            return
        }
        if deletesToTrash {
            trashNotices.removeAll { $0.reason == .deleted }
            trashNotices.append(TrashNotice(name: target.remote.displayName, reason: .deleted))
        }
        forgetDeleted(target)
    }

    public func deleteDownloadForGood(_ target: DownloadTarget) {
        try? FileManager.default.removeItem(at: target.localURL)
        forgetDeleted(target)
    }

    public func dismiss(_ notice: TrashNotice) {
        trashNotices.removeAll { $0.id == notice.id }
    }

    private func forgetDeleted(_ target: DownloadTarget) {
        forget(target)
        refreshDownloadedItems()
    }

    /// Waits for every download, including those still waiting their turn. Used by tests.
    public func waitForDownloads() async {
        while let task = downloadTasks.values.first {
            await task.value
        }
    }

    private func performDownload(_ target: DownloadTarget) async {
        let partial = target.partialURL
        await userRequest?.value
        do {
            let source = try await downloadURL(of: target)
            try await environment.http.download(.get(source), to: partial) { [weak self] fraction in
                Task { @MainActor in self?.reportProgress(fraction, for: target) }
            }
            try await moveIntoPlace(partial, for: target)
            forget(target)
            finishDownload(target)
        } catch {
            if error is CancellationError || Task.isCancelled {
                forget(target)
            } else {
                downloads[target.id] = Self.isInterruption(error) ? .interrupted : .failed(error.localizedDescription)
                refreshPendingCount()
            }
        }
        try? FileManager.default.removeItem(at: partial)
        downloadTasks[target.id] = nil
        startNextWaiting()
    }

    /// Where the file comes from: a public file's own address, or a link its store makes for the signed-in customer.
    private func downloadURL(of target: DownloadTarget) async throws -> URL {
        let remote = target.remote
        if remote.isPublic, let url = URL(string: remote.filePath) { return url }
        guard let provider = providers[remote.source] else {
            throw SourceUnavailableError(operation: "Downloading \(remote.displayName)", store: remote.source.label)
        }
        guard canDownload(target) else { throw SignedOutError(remote) }
        return try await provider.downloadURL(for: remote)
    }

    /// Moves a complete download to its place, unpacking an archive, and takes away the one it replaces.
    func moveIntoPlace(
        _ file: URL, for target: DownloadTarget, extractor: ArchiveExtractor = ArchiveExtractor()
    ) async throws {
        // The save panel has asked about replacing a file saved elsewhere, and the sandbox allows none beside it.
        let removal = target.isSavedElsewhere ? DownloadRemoval(moveToTrash: nil) : environment.removal
        // Unpacking a large archive takes seconds; keep it off the main actor.
        let replacement = try await Task.detached {
            guard !target.isArchive else { return try extractor.extract(file, to: target.localURL, removal: removal) }
            // A file saved elsewhere is downloaded in the temporary folder, so its own folder may not exist yet.
            // Not `try`: the sandbox may refuse this for a folder that is already there, and the move reports
            // a folder that is really missing.
            _ = try? FileManager.default.createDirectory(
                at: target.localURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            return try removal.replace(target.localURL, with: file)
        }.value
        if replacement != .complete {
            trashNotices.append(TrashNotice(name: target.remote.displayName, reason: .replaced(replacement)))
        }
    }

    /// Progress arrives from the network's own queue and may trail the end of the download.
    /// Steps smaller than one percent are dropped: the network reports far more often than
    /// that, and every change redraws the views that show it.
    private func reportProgress(_ fraction: Double, for target: DownloadTarget) {
        guard case let .inProgress(shown) = downloads[target.id] else { return }
        if fraction >= 1 || fraction - shown >= Self.smallestProgressStep {
            downloads[target.id] = .inProgress(fraction)
        }
    }

    private static let smallestProgressStep = 0.01

    /// Tags the new files and shows the title as downloaded.
    func finishDownload(_ target: DownloadTarget) {
        if let item = item(id: target.itemID), !item.tags.isEmpty {
            for file in locator.files(in: target) {
                try? tagger.setTags(item.tags, on: file)
            }
        }
        refreshDownloadedItems()
    }
}

/// A download was asked for while signed out of its store.
struct SignedOutError: Error, LocalizedError {
    let name: String
    let store: String

    init(_ file: RemoteFile) {
        name = file.displayName
        store = file.source.label
    }

    var errorDescription: String? {
        "Downloading \(name) failed: you are signed out of \(store). Sign in under Accounts and try again."
    }
}
