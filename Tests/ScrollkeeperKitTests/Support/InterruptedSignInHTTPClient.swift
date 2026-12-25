import Foundation
@testable import ScrollkeeperKit

/// Answers like `inner`, but runs `work` while the first sign-in's answer is on its way.
final class InterruptedSignInHTTPClient: HTTPClient, @unchecked Sendable {
    private let inner: StubHTTPClient
    private let lock = NSLock()
    private var work: (@Sendable () async -> Void)?

    init(inner: StubHTTPClient) {
        self.inner = inner
    }

    func duringFirstSignIn(_ work: @escaping @Sendable () async -> Void) {
        lock.withLock { self.work = work }
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let response = try await inner.send(request)
        if request.httpMethod == "POST", let work = takeWork() {
            await work()
        }
        return response
    }

    func download(_ request: URLRequest, to destination: URL, progress: @escaping ProgressHandler) async throws {
        try await inner.download(request, to: destination, progress: progress)
    }

    private func takeWork() -> (@Sendable () async -> Void)? {
        lock.withLock {
            defer { work = nil }
            return work
        }
    }
}
