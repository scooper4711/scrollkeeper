import ScrollkeeperKit
import SwiftUI
import WebKit

/// MyMiniFactory's own website, in which the user downloads what they bought; Scrollkeeper keeps the PDFs.
struct MyMiniFactoryBrowser: View {
    /// The Mac's window for the browser.
    static let windowID = "myminifactory"

    @Environment(MyMiniFactoryBrowserModel.self) private var model

    /// The rules hold whichever way the browser is opened (Settings, an edition, the Mac's Window menu): not in the
    /// demo library, and opening it adds the store, so Remove is there to sign it out (library-manager 18.12).
    var body: some View {
        if model.library.isDemo {
            ContentUnavailableView(
                "Not in the Demo Library", systemImage: "books.vertical",
                description: Text("Leave the demo library to add MyMiniFactory.")
            )
            .navigationTitle("MyMiniFactory")
        } else {
            browser
                .task { await addStore() }
        }
    }

    /// Each opening adds the store and, when no page is open (the first time, or after Remove), loads the library:
    /// the user opened the browser.
    private func addStore() async {
        if model.isBlank {
            model.showLibrary()
        }
        if model.library.account(for: .myMiniFactory) == .signedOut {
            await model.library.addMyMiniFactory()
        }
    }

    private var browser: some View {
        VStack(spacing: 0) {
            Text(Self.explanation)
                .multilineTextAlignment(.center)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(6)
            Divider()
            WebViewContainer(webView: model.webView)
            if !model.downloads.isEmpty {
                Divider()
                BrowserDownloadsList()
            }
        }
        .navigationTitle(model.pageTitle.isEmpty ? "MyMiniFactory" : model.pageTitle)
        .toolbar { navigationControls }
    }

    private static let explanation = "Scrollkeeper doesn't read your MyMiniFactory library by itself: click "
        + "Download on an item here, and its PDFs join your library. The rest of the download is left out."

    @ToolbarContentBuilder
    private var navigationControls: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { model.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                .disabled(!model.canGoBack)
            Button { model.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                .disabled(!model.canGoForward)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if model.isLoading {
                ProgressView().controlSize(.small)
            } else {
                Button { model.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
            }
            Button { model.showLibrary() } label: { Label("My Library", systemImage: "books.vertical") }
                .help("Show your MyMiniFactory library")
        }
    }
}

/// The files the browser downloaded, and what became of each.
private struct BrowserDownloadsList: View {
    @Environment(MyMiniFactoryBrowserModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Downloads").font(.headline)
                Spacer()
                Button("Clear", action: model.clearFinished)
                    .controlSize(.small)
                    .disabled(!model.downloads.contains { !$0.isRunning })
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.downloads) { BrowserDownloadRow(download: $0) }
                }
            }
            .frame(maxHeight: 120)
        }
        .padding(8)
    }
}

private struct BrowserDownloadRow: View {
    let download: BrowserDownload

    var body: some View {
        HStack {
            Text(download.name).lineLimit(1).truncationMode(.middle)
            Spacer()
            status
        }
        .font(.caption)
    }

    @ViewBuilder
    private var status: some View {
        switch download.state {
        case let .downloading(fraction):
            ProgressView(value: fraction).frame(width: 90)
        case .filing:
            Text("Keeping the PDFs…").foregroundStyle(.secondary)
        case let .kept(title, count):
            Label("\(count == 1 ? "1 PDF" : "\(count) PDFs") in \(title)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case let .failed(message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .lineLimit(2)
        }
    }
}

/// Opens the MyMiniFactory browser: its window on the Mac, a sheet over the library on the iPad.
struct OpenMyMiniFactoryButton: View {
    let title: String
    /// Runs before the browser opens.
    var onOpen: () -> Void = {}
    @Environment(MyMiniFactoryBrowserModel.self) private var model
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        Button(title) {
            onOpen()
            #if os(macOS)
            openWindow(id: MyMiniFactoryBrowser.windowID)
            #else
            model.isPresented = true
            #endif
        }
    }
}

#if os(macOS)
private struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView { webView }

    func updateNSView(_ view: WKWebView, context: Context) {}
}
#else
private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ view: WKWebView, context: Context) {}
}
#endif

/// The browser as the iPad shows it: a sheet with a Done button.
struct MyMiniFactoryBrowserSheet: ViewModifier {
    @Environment(MyMiniFactoryBrowserModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        content.sheet(isPresented: $model.isPresented) {
            NavigationStack {
                MyMiniFactoryBrowser()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { model.isPresented = false }
                        }
                    }
            }
            .environment(model)
        }
    }
}
