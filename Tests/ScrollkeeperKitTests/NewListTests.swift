#if os(macOS)
import AppKit
@testable import ScrollkeeperKit
@testable import ScrollkeeperUI
import SwiftUI
import Testing

/// Clearing a search froze the Mac's list for seconds and its table for minutes (#226). AppKit doesn't freeze where
/// nobody is logged in, as on the CI Macs, so these look at what prevents it, not at the time.
/// One after another: their windows keep the main thread busy, and between two of them the other tests get a turn.
@MainActor
@Suite(.serialized) struct NewListTests {
    private let harness = StoreHarness(account: nil)

    @Test func theListIsNewWhenTitlesComeInAndNotWhenTheyOnlyGo() {
        let store = harness.makeStore(titles: 600)
        expect(store, isNew: false) { store.query.searchText = "Title 45" }
        expect(store, isNew: false) { store.query.searchText = "Title 450" }
        expect(store, isNew: true) { store.query.searchText = "Title 45" }
        expect(store, isNew: true) { store.query.searchText = "" }
        expect(store, isNew: false) { store.query.downloadStates = [.downloaded] }
        expect(store, isNew: true) { store.query.clearFilters() }
        expect(store, isNew: false) { store.query.scope = .downloaded }
        expect(store, isNew: true) { store.query.scope = .all }
    }

    @Test func theListIsNewInAnotherOrderOnly() {
        let store = harness.makeStore(titles: 600)
        expect(store, isNew: true) {
            store.sortOrder = [KeyPathComparator(\LibraryTitle.titleSortKey, order: .reverse)]
        }
        expect(store, isNew: false) { store.sortOrder = store.sortOrder }
    }

    @Test func titlesASyncAddsLeaveTheListAsItIs() {
        let store = harness.makeStore(titles: 600)
        expect(store, isNew: false) {
            store.items = StoreHarness.titles(700)
            store.refreshVisibleItems()
        }
        #expect(store.visibleItems.count == 700)
    }

    @Test(arguments: [ViewMode.list, .columns])
    func clearingASearchShowsANewList(in mode: ViewMode) async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await ListWindow(store: store, mode: mode)
        let whole = try page.shownTable()

        store.query.searchText = "Title 450"
        #expect(try await page.wait { page.table?.numberOfRows == 1 })
        #expect(page.table === whole)
        store.query.searchText = ""
        #expect(try await page.wait { page.table?.numberOfRows == 600 && page.table !== whole })
        #expect(whole.numberOfRows == 1, "The old one froze when it got the titles before the new one did.")
    }

    /// The new list waits for the old one to leave, not for a time that a busy Mac could let pass unused.
    @Test(arguments: [ViewMode.list, .columns])
    func aBusyMacShowsANewListToo(in mode: ViewMode) async throws {
        let store = harness.makeStore(titles: 600)
        store.query.searchText = "Title 450"
        let page = try await ListWindow(store: store, mode: mode)
        let found = try page.shownTable()

        store.query.searchText = ""
        usleep(300_000)
        #expect(try await page.wait { page.table?.numberOfRows == 600 && page.table !== found })
        #expect(found.numberOfRows == 1)
    }

    @Test(arguments: [ViewMode.list, .columns])
    func anotherOrderShowsANewList(in mode: ViewMode) async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await ListWindow(store: store, mode: mode)
        let whole = try page.shownTable()

        store.sortOrder = [KeyPathComparator(\LibraryTitle.titleSortKey, order: .reverse)]
        #expect(try await page.wait { page.table?.numberOfRows == 600 && page.table !== whole })
    }

    @Test(arguments: [ViewMode.list, .columns])
    func anotherOrderLeavesTheKeyboardInTheList(in mode: ViewMode) async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await ListWindow(store: store, mode: mode)
        let whole = try page.shownTable()
        page.giveKeyboard(to: whole)

        for order in [SortOrder.reverse, .forward] {
            let old = page.table
            store.sortOrder = [KeyPathComparator(\LibraryTitle.titleSortKey, order: order)]
            #expect(try await page.wait { page.table != nil && page.table !== old && page.tableHasKeyboard })
        }
    }

    @Test(arguments: [ViewMode.list, .columns])
    func clearingASearchLeavesTheKeyboardWhereItIs(in mode: ViewMode) async throws {
        let store = harness.makeStore(titles: 600)
        store.query.searchText = "Title 450"
        let page = try await ListWindow(store: store, mode: mode)
        page.giveKeyboard(to: page.searchField)
        let found = try page.shownTable()

        store.query.searchText = ""
        #expect(try await page.wait { page.table?.numberOfRows == 600 && page.table !== found })
        // Long enough for a list that would take the keyboard: it does so when it shows.
        try await Task.sleep(for: .milliseconds(400))
        #expect(page.searchFieldHasKeyboard)
    }

    /// A table that kept every row it has shown took seconds to leave after a long scroll. If this fails on a new
    /// macOS, see `useOneRowHeight`. Where nobody is logged in, as on the CI Macs, the rows may never be made: there
    /// only the first line says something, and the count is proof on a Mac with a screen.
    @Test func theTableKeepsOnlyTheRowsAroundTheVisibleOnes() async throws {
        let page = try await ListWindow(store: harness.makeStore(titles: 600), mode: .columns)
        #expect(try page.shownTable().usesAutomaticRowHeights == false)
        try await page.scrollToTheEnd()
        #expect(try page.keptRows() < 100)
    }

    /// The rows of the list may differ in height, so it must never get the table's one height.
    @Test func theListKeepsAHeightForEachRow() async throws {
        let page = try await ListWindow(store: harness.makeStore(titles: 600), mode: .list)
        #expect(try page.shownTable().usesAutomaticRowHeights)
    }

    /// Only the list: a table takes no selection from outside in a window nobody can see.
    @Test func theTitleChosenInASearchShowsAgainInTheWholeList() async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await ListWindow(store: store, mode: .list)
        store.query.searchText = "Title 450"
        #expect(try await page.wait { page.table?.numberOfRows == 1 })
        try page.shownTable().selectRowIndexes([0], byExtendingSelection: false)
        #expect(try await page.wait { page.model.selection == "450" })

        store.query.searchText = ""
        #expect(try await page.wait { page.table?.numberOfRows == 600 && page.showsSelectedRow })
        #expect(page.model.selection == "450")
    }

    private func expect(
        _ store: LibraryStore, isNew: Bool, at step: SourceLocation = #_sourceLocation, after change: () -> Void
    ) {
        let before = store.listNumber
        change()
        #expect((store.listNumber != before) == isNew, sourceLocation: step)
    }
}

@MainActor @Observable
private final class ListModel {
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
private final class ListWindow {
    let model = ListModel()
    /// Stands for the search field in the toolbar.
    let searchField = NSTextField(frame: NSRect(x: 0, y: 0, width: 80, height: 20))
    private let window: NSWindow

    init(store: LibraryStore, mode: ViewMode) async throws {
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
        return table.visibleRect.contains(CGPoint(x: 10, y: table.rect(ofRow: table.selectedRow).midY))
    }

    /// Waits until `isTrue`, for half a minute at most: a busy Mac draws a window late. False if it never is.
    func wait(until isTrue: () -> Bool) async throws -> Bool {
        for _ in 0..<600 where !isTrue() { try await Task.sleep(for: .milliseconds(50)) }
        return isTrue()
    }
}

private extension StoreHarness {
    static func titles(_ count: Int) -> [LibraryTitle] {
        (0..<count).map { number in
            var item = LibraryTitle(id: String(number), sku: String(number), title: "Title \(number)", editions: [])
            item.titleSortKey = String(1000 + number)
            item.searchText = "title \(number)"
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
#endif
