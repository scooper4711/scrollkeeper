import Foundation
import ScrollkeeperKit
import WebKit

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
        // A PDF the server would show is kept like any download: this browser has no use for showing one.
        let isPDF = response.isForMainFrame && response.response.mimeType?.lowercased() == "application/pdf"
        if isAttachment || isPDF || !response.canShowMIMEType { return .download }
        if response.isForMainFrame, let url = response.response.url, !Self.isMyMiniFactory(url) {
            // A download address that ended on another site's page isn't the next download's.
            lastDownloadLink = nil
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
