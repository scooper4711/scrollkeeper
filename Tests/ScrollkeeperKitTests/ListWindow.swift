#if os(macOS)
import AppKit
@testable import ScrollkeeperKit
@testable import ScrollkeeperUI
import SwiftUI
import Testing

@MainActor @Observable
final class ListModel {
    var selection: LibraryTitle.ID?
}

private struct ListPage: View {
    @Bindable var model: ListModel
    let mode: ViewMode

    var body: some View {
        if mode == .list {
            TitleListView(selection: $model.selection)
        } else {
            TitleTableView(selection: $model.selection)
        }
    }
}

/// The list or the table in a window of its own.
@MainActor
final class ListWindow {
    let model = ListModel()
    /// Stands for the search field in the toolbar.
    let searchField = NSTextField(frame: NSRect(x: 0, y: 0, width: 80, height: 20))
    private let window: NSWindow

    init(store: LibraryStore, mode: ViewMode, selection: LibraryTitle.ID? = nil) async throws {
        model.selection = selection
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700), styleMask: [.titled],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ListPage(model: model, mode: mode).environment(store))
        window.contentView?.addSubview(searchField)
        window.orderBack(nil)
        try #require(await wait { self.table?.numberOfRows == store.visibleItems.count })
        // The views look for their table in a task of their own. This one queues behind it, as a click would.
        await Task { /* Nothing to do. */ }.value
    }

    isolated deinit {
        window.close()
    }

    var table: NSTableView? {
        func tables(in view: NSView) -> [NSTableView] {
            (view as? NSTableView).map { [$0] } ?? view.subviews.flatMap(tables)
        }
        return window.contentView.flatMap { tables(in: $0).first }
    }

    /// In steps, so that every row shows on the way.
    func scrollToTheEnd() async throws {
        let table = try shownTable()
        for top in stride(from: 0, to: table.bounds.height, by: 500) {
            table.scroll(CGPoint(x: 0, y: top))
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    func keptRows() throws -> Int {
        try shownTable().subviews.count { $0 is NSTableRowView }
    }

    /// A title's page beside the list takes some of its width.
    func setWidth(_ width: CGFloat) {
        window.setContentSize(NSSize(width: width, height: 700))
    }

    func giveKeyboard(to view: NSView) {
        window.makeFirstResponder(view)
    }

    var tableHasKeyboard: Bool { table != nil && window.firstResponder === table }
    /// A field that is typed in hands the keyboard to an editor inside it.
    var searchFieldHasKeyboard: Bool { searchField.currentEditor() != nil }

    func shownTable() throws -> NSTableView {
        try #require(table)
    }

    var showsSelectedRow: Bool {
        guard let table, table.selectedRow >= 0 else { return false }
        return showsRow(table.selectedRow)
    }

    /// The first row in sight.
    var firstRow: Int { table.map { $0.rows(in: $0.visibleRect).location } ?? -1 }

    func showsRow(_ row: Int) -> Bool {
        guard let table, row < table.numberOfRows else { return false }
        return table.visibleRect.contains(CGPoint(x: 10, y: table.rect(ofRow: row).midY))
    }

    /// Waits until `isTrue`, for half a minute at most: a busy Mac draws a window late. False if it never is.
    func wait(until isTrue: () -> Bool) async throws -> Bool {
        for _ in 0..<600 where !isTrue() { try await Task.sleep(for: .milliseconds(50)) }
        return isTrue()
    }
}

extension StoreHarness {
    static func titles(_ count: Int) -> [LibraryTitle] {
        (0..<count).map { number in
            var item = LibraryTitle(id: String(number), sku: String(number), title: "Title \(number)", editions: [])
            item.titleSortKey = String(1000 + number)
            item.searchText = "title \(number)"
            if number.isMultiple(of: 3) { item.classification.productLine = .adventure }
            return item
        }
    }

    /// A store that lists made-up titles, without a sync.
    func makeStore(titles count: Int) -> LibraryStore {
        let store = LibraryStore(environment: environment)
        store.items = Self.titles(count)
        store.refreshVisibleItems()
        return store
    }
}

/// What takes titles out of the list. Each leaves more than fit in the window.
enum Narrowing: CaseIterable {
    case search, sidebar, filter

    func apply(to query: inout LibraryQuery) {
        switch self {
        case .search: query.searchText = "Title 4"
        case .sidebar: query.scope = .productLine(.adventure)
        case .filter: query.productLines = [.adventure]
        }
    }
}
#endif
