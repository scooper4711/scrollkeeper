public enum DownloadState: Equatable, Sendable {
    /// Queued behind the downloads that are running.
    case waiting
    case inProgress(Double)
    /// Cut off by a lost connection or by the app being put to sleep; it resumes by itself.
    case interrupted
    case failed(String)

    /// True while the download is running or waiting for its turn.
    public var isPending: Bool {
        switch self {
        case .waiting, .inProgress: true
        case .interrupted, .failed: false
        }
    }
}

/// One download as the downloads list shows it.
public struct DownloadJob: Identifiable, Equatable, Sendable {
    public let target: DownloadTarget
    public let state: DownloadState

    public var id: String { target.id }

    public var name: String { target.remote.displayName }
}
