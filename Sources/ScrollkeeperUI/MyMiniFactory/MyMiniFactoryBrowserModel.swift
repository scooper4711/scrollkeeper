import Foundation
import Observation
import ScrollkeeperKit
import WebKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// One file the MyMiniFactory browser downloaded, as its downloads list shows it.
struct BrowserDownload: Identifiable, Equatable {
    enum State: Equatable {
        case downloading(Double)
        case filing
        case kept(title: String, pdfCount: Int)
        case failed(String)
    }

    let id = UUID()
    var name: String
    var state: State

    var isDownloading: Bool {
        if case .downloading = state { return true }
        return false
    }

    /// True until the file has been kept or has failed.
    var isRunning: Bool { isDownloading || state == .filing }
}

/// The browser in which the user downloads from their MyMiniFactory library (library-manager 18.1).
///
/// Scrollkeeper makes no request to MyMiniFactory itself: this web view does, as the user's browser, and only when
/// the user clicks. It keeps its sign-in in a data store of its own, and adds Scrollkeeper's name to WebKit's agent.
/// What it downloads is handed to `LibraryStore.fileMyMiniFactoryDownload`, which keeps the PDFs.
@MainActor
@Observable
final class MyMiniFactoryBrowserModel: NSObject {
    static let libraryURL = URL(string: MyMiniFactoryMapping.libraryAddress) ?? URL(filePath: "/")
    /// The data store's identifier: fixed, so the sign-in lasts between launches.
    private static let dataStoreID = UUID(uuidString: "5C6E1F0A-4D2B-4B8E-9F3A-2D7C8E1B6A40") ?? UUID()

    private(set) var downloads: [BrowserDownload] = []
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var isLoading = false
    private(set) var pageTitle = ""
    /// The iPad shows the browser as a sheet while this is true; the Mac opens its window instead.
    var isPresented = false

    /// The library to file downloads into; the session's current one.
    @ObservationIgnored private let store: @MainActor () -> LibraryStore
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var active: [ObjectIdentifier: ActiveDownload] = [:]
    @ObservationIgnored private(set) lazy var webView: WKWebView = makeWebView()
    @ObservationIgnored private var hasWebView = false
    /// The last MyMiniFactory download address navigated to: a download redirected to a CDN has that address as its
    /// own, so this one, which names the item and archive, is what it is filed by.
    @ObservationIgnored private var lastDownloadLink: URL?

    init(store: @escaping @MainActor () -> LibraryStore) {
        self.store = store
    }

    /// The library downloads are filed into.
    var library: LibraryStore { store() }

    func goBack() { webView.goBack() }

    func goForward() { webView.goForward() }

    func reload() { webView.reload() }

    func showLibrary() { webView.load(URLRequest(url: Self.libraryURL)) }

    /// Clears the finished downloads from the list.
    func clearFinished() {
        downloads.removeAll { !$0.isRunning }
    }

    /// Signs the browser out: removes its cookies and everything else it kept, as when MyMiniFactory is removed.
    /// A browser that was never opened is not made for this: that would load MyMiniFactory's page unasked. Downloads
    /// on their way are canceled, so none files itself, and adds the store again, afterwards.
    func forgetWebsiteData() async {
        for entry in active.values {
            entry.download.cancel { _ in }
            if let file = entry.file { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        }
        active = [:]
        lastDownloadLink = nil
        let dataStore = hasWebView ? webView.configuration.websiteDataStore : Self.dataStore
        await dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        downloads = []
        if hasWebView { showLibrary() }
    }

    private static var dataStore: WKWebsiteDataStore { WKWebsiteDataStore(forIdentifier: dataStoreID) }

    private func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        hasWebView = true
        configuration.websiteDataStore = Self.dataStore
        configuration.applicationNameForUserAgent = URLSessionHTTPClient.appUserAgent
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.uiDelegate = self
        observations = [
            view.observe(\.canGoBack) { [weak self] view, _ in self?.update { $0.canGoBack = view.canGoBack } },
            view.observe(\.canGoForward) { [weak self] view, _ in
                self?.update { $0.canGoForward = view.canGoForward }
            },
            view.observe(\.isLoading) { [weak self] view, _ in self?.update { $0.isLoading = view.isLoading } },
            view.observe(\.title) { [weak self] view, _ in self?.update { $0.pageTitle = view.title ?? "" } }
        ]
        view.load(URLRequest(url: Self.libraryURL))
        return view
    }

    /// KVO calls back on the main thread for a web view; this says so to the compiler.
    nonisolated private func update(_ change: @escaping @MainActor (MyMiniFactoryBrowserModel) -> Void) {
        MainActor.assumeIsolated { change(self) }
    }

    fileprivate func begin(_ download: WKDownload) {
        download.delegate = self
        let address = MyMiniFactoryLink.filingAddress(own: download.originalRequest?.url, remembered: lastDownloadLink)
        lastDownloadLink = nil
        let entry = BrowserDownload(name: "Download", state: .downloading(0))
        downloads.append(entry)
        let progress = download.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            let fraction = progress.fractionCompleted
            Task { @MainActor in self?.setState(.downloading(fraction), of: entry.id, onlyWhileDownloading: true) }
        }
        active[ObjectIdentifier(download)] = ActiveDownload(
            download: download, entryID: entry.id, progress: progress, address: address
        )
    }

    fileprivate func destination(for download: WKDownload, suggestedName: String) -> URL? {
        guard var entry = active[ObjectIdentifier(download)] else { return nil }
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "MyMiniFactory-" + UUID().uuidString, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Only a name: the folder holding it is deleted once it is filed.
        let lastPart = (suggestedName as NSString).lastPathComponent
        let name = lastPart.isEmpty || lastPart == ".." || lastPart == "/" ? "download" : lastPart
        entry.file = folder.appending(path: name)
        entry.name = name
        active[ObjectIdentifier(download)] = entry
        rename(entry.entryID, to: name)
        return entry.file
    }

    fileprivate func finish(_ download: WKDownload) {
        guard let entry = active.removeValue(forKey: ObjectIdentifier(download)), let file = entry.file else { return }
        setState(.filing, of: entry.entryID)
        Task {
            do {
                let filing = try await store().fileMyMiniFactoryDownload(file, from: entry.address, named: entry.name)
                setState(.kept(title: filing.title, pdfCount: filing.pdfCount), of: entry.entryID)
            } catch {
                setState(.failed(Self.failureText(for: error)), of: entry.entryID)
            }
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
    }

    fileprivate func fail(_ download: WKDownload, error: Error) {
        guard let entry = active.removeValue(forKey: ObjectIdentifier(download)) else { return }
        setState(.failed("Downloading \(entry.name) failed: \(error.localizedDescription)"), of: entry.entryID)
        if let file = entry.file {
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
    }

    /// The file is removed whatever went wrong; except for one without PDFs, the user may want it again.
    private static func failureText(for error: Error) -> String {
        let text = FailureMessage.text(for: error)
        if case MyMiniFactoryError.noPDFs = error { return text }
        return text + " The downloaded file was removed; download it again to try once more."
    }

    /// True for myminifactory.com and its subdomains.
    static func isMyMiniFactory(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return host == "myminifactory.com" || host.hasSuffix(".myminifactory.com")
    }

    private static func openOutside(_ url: URL) {
        guard url.scheme == "https" || url.scheme == "http" || url.scheme == "mailto" else { return }
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }

    private func rename(_ id: UUID, to name: String) {
        guard let index = downloads.firstIndex(where: { $0.id == id }) else { return }
        downloads[index].name = name
    }

    private func setState(_ state: BrowserDownload.State, of id: UUID, onlyWhileDownloading: Bool = false) {
        guard let index = downloads.firstIndex(where: { $0.id == id }) else { return }
        if onlyWhileDownloading, !downloads[index].isDownloading { return }
        downloads[index].state = state
    }

    /// A download on its way: its row in the list, and where it is saved once WebKit has asked.
    private struct ActiveDownload {
        let download: WKDownload
        let entryID: UUID
        let progress: NSKeyValueObservation
        /// The myminifactory.com address it was asked for, when known.
        let address: URL?
        var file: URL?
        var name = "download"
    }
}

extension MyMiniFactoryBrowserModel: WKNavigationDelegate {
    /// A link the user clicks to another website opens in their own browser: this one is for MyMiniFactory.
    /// Redirects, such as a sign-in's or a download's, stay here.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async
        -> WKNavigationActionPolicy {
        if let url = action.request.url, MyMiniFactoryLink(url: url) != nil {
            lastDownloadLink = url
        }
        if action.shouldPerformDownload { return .download }
        if action.navigationType == .linkActivated, let url = action.request.url, !Self.isMyMiniFactory(url) {
            Self.openOutside(url)
            return .cancel
        }
        return .allow
    }

    /// What the page can't show, or sends as an attachment (a zip, a PDF to save), is downloaded, from any host. A
    /// page of another website, reached by a redirect or a script, isn't shown here but in the user's own browser
    /// (library-manager 18.10).
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async
        -> WKNavigationResponsePolicy {
        let disposition = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
        let isAttachment = disposition?.lowercased().hasPrefix("attachment") == true
        if isAttachment || !response.canShowMIMEType { return .download }
        if response.isForMainFrame, let url = response.response.url, !Self.isMyMiniFactory(url) {
            Self.openOutside(url)
            return .cancel
        }
        if response.isForMainFrame {
            // The remembered address led to a page, not a download.
            lastDownloadLink = nil
        }
        return .allow
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        begin(download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        begin(download)
    }
}

extension MyMiniFactoryBrowserModel: WKUIDelegate {
    /// A link that opens a new window opens in this one: the browser has a single page.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, !Self.isMyMiniFactory(url) {
            Self.openOutside(url)
        } else {
            webView.load(action.request)
        }
        return nil
    }
}

extension MyMiniFactoryBrowserModel: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String) async -> URL? {
        destination(for: download, suggestedName: suggestedFilename)
    }

    func downloadDidFinish(_ download: WKDownload) {
        finish(download)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        fail(download, error: error)
    }
}
