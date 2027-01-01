#if os(macOS)
import AppKit
@testable import ScrollkeeperKit
@testable import ScrollkeeperUI
import SwiftUI
import Testing

/// A search made far down in the covers opened below its first matches (#235).
@MainActor
@Suite(.serialized) struct CoversStartTests {
    private let harness = StoreHarness(account: nil)

    @Test(arguments: Narrowing.allCases)
    func whatIsLeftAfterALongScrollShowsFromItsStart(by step: Narrowing) async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await CoversWindow(store: store)
        try await page.scrollToTheEnd()
        #expect(page.top > 5000)

        step.apply(to: &store.query)

        #expect(try await page.wait { page.top == 0 })
    }

    @Test func clearingASearchAndTitlesASyncAddsLeaveTheCoversWhereTheyAre() async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await CoversWindow(store: store)
        try await page.scrollToTheEnd()
        // In the open window, so that the covers were sent to their top before.
        store.query.searchText = "Title 4"
        #expect(try await page.wait { page.top == 0 })
        let found = page.height
        try await page.scrollToTheEnd()
        let end = page.top
        #expect(end > 5000)

        store.query.searchText = ""
        #expect(try await page.wait { page.height > found })
        // Long enough for a scroll that shouldn't come.
        try await Task.sleep(for: .milliseconds(300))
        #expect(page.top == end)

        let whole = page.height
        store.items = StoreHarness.titles(700)
        store.refreshVisibleItems()
        #expect(try await page.wait { page.height > whole })
        try await Task.sleep(for: .milliseconds(300))
        #expect(page.top == end)
    }
}

/// The covers in a window of their own.
@MainActor
private final class CoversWindow {
    private let window: NSWindow
    private let size = CGSize(width: 1000, height: 700)

    init(store: LibraryStore) async throws {
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let covers = CoverGridView(selection: .constant(nil)).frame(width: size.width, height: size.height)
        window.contentView = NSHostingView(rootView: covers.environment(store))
        window.orderBack(nil)
        try #require(await wait { self.height > self.size.height })
    }

    isolated deinit {
        window.close()
    }

    private var pane: NSScrollView? {
        func panes(in view: NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(panes)
        }
        return window.contentView.flatMap { panes(in: $0).first }
    }

    var top: CGFloat { pane?.contentView.bounds.minY ?? -1 }
    var height: CGFloat { pane?.documentView?.frame.height ?? 0 }

    /// In steps, so that every cover shows on the way.
    func scrollToTheEnd() async throws {
        let pane = try #require(pane)
        for top in stride(from: 0, to: height - size.height, by: 400) {
            pane.contentView.scroll(to: CGPoint(x: 0, y: top))
            pane.reflectScrolledClipView(pane.contentView)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Waits until `isTrue`, for half a minute at most: a busy Mac draws a window late. False if it never is.
    func wait(until isTrue: () -> Bool) async throws -> Bool {
        for _ in 0..<600 where !isTrue() { try await Task.sleep(for: .milliseconds(50)) }
        return isTrue()
    }
}
#endif
