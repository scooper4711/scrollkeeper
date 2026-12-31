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

    /// Far down a long list, a search or a filter showed the end of what it left (#235).
    @Test(arguments: [ViewMode.list, .columns], Narrowing.allCases)
    fileprivate func whatIsLeftAfterALongScrollShowsFromItsStart(in mode: ViewMode, by step: Narrowing) async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await ListWindow(store: store, mode: mode)
        let whole = try page.shownTable()
        try await page.scrollToTheEnd()
        #expect(!page.showsRow(0))

        step.apply(to: &store.query)
        #expect(try await page.wait { page.table?.numberOfRows == store.visibleItems.count })
        try await Task.sleep(for: .milliseconds(300))
        #expect(page.showsRow(0), "Starts at row \(page.firstRow) of \(store.visibleItems.count)")
        #expect(page.table === whole)
    }

    /// Somebody reads far down while a sync adds titles.
    @Test(arguments: [ViewMode.list, .columns])
    func titlesASyncAddsLeaveTheListWhereItIs(in mode: ViewMode) async throws {
        let store = harness.makeStore(titles: 600)
        store.query.searchText = "Title"
        let page = try await ListWindow(store: store, mode: mode)
        try await page.scrollToTheEnd()
        let first = page.firstRow
        #expect(first > 0)

        store.items = StoreHarness.titles(700)
        store.refreshVisibleItems()
        #expect(try await page.wait { page.table?.numberOfRows == 700 })
        try await Task.sleep(for: .milliseconds(300))
        #expect(page.firstRow == first)
    }

    /// The everyday case: the list stays, and the title chosen in it is among the matches far down.
    @Test func aSearchInTheWholeListShowsItsFirstMatchAndNotTheChosenTitle() async throws {
        let store = harness.makeStore(titles: 600)
        let page = try await ListWindow(store: store, mode: .list)
        let whole = try page.shownTable()
        try await page.scrollToTheEnd()
        whole.selectRowIndexes([499], byExtendingSelection: false)
        #expect(try await page.wait { page.model.selection == "499" })

        store.query.searchText = "Title 4"
        #expect(try await page.wait { page.table?.numberOfRows == store.visibleItems.count })
        try await Task.sleep(for: .milliseconds(600))
        #expect(page.showsRow(0))
        #expect(page.table === whole)
        #expect(page.model.selection == "499")
    }

    /// Its page opens beside the list, and closes again. Only the list: a table takes no selection in a
    /// window nobody can see.
    @Test func lookingAtATitleFoundLeavesTheListWhereItIs() async throws {
        let store = harness.makeStore(titles: 600)
        store.query.searchText = "Title"
        let page = try await ListWindow(store: store, mode: .list)
        try await page.scrollToTheEnd()
        let first = page.firstRow
        #expect(first > 0)

        try page.shownTable().selectRowIndexes([first + 3], byExtendingSelection: false)
        #expect(try await page.wait { page.model.selection == String(first + 3) })
        page.setWidth(700)
        try await Task.sleep(for: .milliseconds(300))
        page.setWidth(1100)
        try await Task.sleep(for: .milliseconds(300))
        #expect(page.firstRow == first)
    }

    /// The first match, also when the chosen title is among them; clearing the search goes back to the chosen one.
    @Test func aSearchShowsItsFirstMatchAndNotTheChosenTitle() async throws {
        let store = harness.makeStore(titles: 600)
        store.query.searchText = "Title 499"
        let page = try await ListWindow(store: store, mode: .list)
        try page.shownTable().selectRowIndexes([0], byExtendingSelection: false)
        #expect(try await page.wait { page.model.selection == "499" })

        store.query.searchText = "Title 4"
        #expect(try await page.wait { page.table?.numberOfRows == store.visibleItems.count })
        // Long enough for a list that would go to the chosen title: it does so in its first 300 milliseconds.
        try await Task.sleep(for: .milliseconds(600))
        #expect(page.showsRow(0))
        store.query.searchText = ""
        #expect(try await page.wait { page.table?.numberOfRows == 600 && page.showsSelectedRow })
    }

    /// Changing from the table to the list during a search isn't a new search.
    @Test func aListOpenedDuringASearchShowsTheChosenTitle() async throws {
        let store = harness.makeStore(titles: 600)
        store.query.searchText = "Title 4"
        let page = try await ListWindow(store: store, mode: .list, selection: "499")
        #expect(try await page.wait { page.showsSelectedRow })
        #expect(!page.showsRow(0))
    }

    private func expect(
        _ store: LibraryStore, isNew: Bool, at step: SourceLocation = #_sourceLocation, after change: () -> Void
    ) {
        let before = store.listNumber
        change()
        #expect((store.listNumber != before) == isNew, sourceLocation: step)
    }
}

/// What takes titles out of the list. Each leaves more than fit in the window.
private enum Narrowing: CaseIterable {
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
