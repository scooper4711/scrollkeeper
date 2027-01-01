import ScrollkeeperKit
import SwiftUI

/// Shows the Mac's list or table, and makes it a new one when the store asks for it, scrolled to the chosen title.
/// A search, a filter or a choice in the sidebar starts at its first title.
///
/// Moving the few titles a search left back among all the others, or sorting them all, AppKit works through every row
/// between them: ten seconds for a list of 2,000 titles, minutes for a table (#226). A new one only makes the rows
/// that show. Between the two there is none for a moment: with a new `.id` instead, SwiftUI gives the titles to the old
/// one first.
struct NewListWhenNeeded<Titles: View>: View {
    @Environment(LibraryStore.self) private var store
    let selection: LibraryTitle.ID?
    /// Makes the list or the table. Reads the titles from the store only here, so that no old one hears of them.
    @ViewBuilder let titles: ([LibraryTitle]) -> Titles
    /// The store's `listNumber` that the list on screen was made for.
    @State private var shownNumber: Int?
    #if os(macOS)
    /// The search the list on screen was last scrolled for; none before the first list.
    @State private var shownSearch: String?
    @State private var shownList = ShownList()
    #endif

    var body: some View {
        #if os(macOS)
        ScrollViewReader { reader in
            if shownNumber == store.listNumber {
                titles(store.visibleItems)
                    .background(TableBehind { shownList.listShows($0) })
                    .onChange(of: store.query.searchText) { noteSearch() }
                    .modifier(StartsAtFirstTitle { _ in showFirstTitle() })
                    .task { await showStart(with: reader) }
            } else {
                EmptyMoment(listLeaves: shownList.listLeaves) { shownNumber = store.listNumber }
                    .id(store.listNumber)
            }
        }
        #else
        ScrollViewReader { reader in
            titles(store.visibleItems)
                .modifier(StartsAtFirstTitle { reader.scrollTo($0, anchor: .top) })
        }
        #endif
    }

    #if os(macOS)
    /// A new list is at its top already, where another search belongs.
    private func showStart(with reader: ScrollViewProxy) async {
        guard !isNewSearch() else { return }
        await showSelection(with: reader)
    }

    /// Not when a new list is on its way: that one asks `isNewSearch` itself. The scroll below happens in the same
    /// update and doesn't read this, so their order doesn't matter.
    private func noteSearch() {
        guard shownNumber == store.listNumber else { return }
        shownSearch = store.query.searchText
    }

    /// For a search or a filter that only takes titles out, which keeps the list. Asks AppKit, since a table doesn't
    /// scroll for a `ScrollViewReader`.
    private func showFirstTitle() {
        guard shownNumber == store.listNumber else { return }
        shownList.scrollToTop()
    }

    /// Whether the search has changed since the list was last scrolled. Clearing it isn't a new search, and neither is
    /// the one that was there before this view: a change from list to table keeps the chosen title in sight.
    private func isNewSearch() -> Bool {
        let search = store.query.searchText
        defer { shownSearch = search }
        return shownSearch != nil && search != shownSearch && !search.isEmpty
    }

    /// A list only estimates the heights of rows that haven't shown, so the row can move while the rows around it are
    /// laid out: it is scrolled to again until they have settled, or until the user asks for other titles. A table
    /// doesn't scroll for this.
    private func showSelection(with reader: ScrollViewProxy) async {
        guard let selection else { return }
        let query = store.query
        let passes = 6
        for _ in 0..<passes {
            guard !Task.isCancelled, store.query == query else { return }
            reader.scrollTo(selection)
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
    #endif
}

#if os(macOS)
/// The AppKit table of the list on screen. Gives the new list the keyboard when the old one had it, so that the arrow
/// keys still move through the titles after a sort. The search field keeps it when a search is cleared.
@MainActor
private final class ShownList {
    private weak var table: NSTableView?
    private var newListGetsIt = false

    /// Asked while the old list is still in the window. When it has left already, since the list changed twice at
    /// once, the first answer stays.
    func listLeaves() {
        guard let table, let window = table.window else { return }
        newListGetsIt = window.firstResponder === table
    }

    func listShows(_ table: NSTableView) {
        self.table = table
        defer { newListGetsIt = false }
        // The window itself has it when nothing else took it in between.
        guard newListGetsIt, let window = table.window, window.firstResponder === window else { return }
        window.makeFirstResponder(table)
    }

    /// Does nothing when the first row is in sight.
    func scrollToTop() {
        guard let table, table.numberOfRows > 0 else { return }
        table.scrollRowToVisible(0)
    }
}

/// Nothing, in the place of the list. Says when it is in the window, which is when the old list has left it. Without
/// waiting for that, SwiftUI takes both steps together and keeps the old list; a fixed time would only be a guess.
private struct EmptyMoment: NSViewRepresentable {
    /// Called while the old list is still in the window.
    let listLeaves: @MainActor () -> Void
    let whenInWindow: @MainActor () -> Void

    func makeNSView(context _: Context) -> ArrivalView {
        listLeaves()
        return ArrivalView(whenInWindow: whenInWindow)
    }

    func updateNSView(_: ArrivalView, context _: Context) { /* It says one thing, once. */ }

    final class ArrivalView: NSView {
        private let whenInWindow: @MainActor () -> Void

        init(whenInWindow: @escaping @MainActor () -> Void) {
            self.whenInWindow = whenInWindow
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) { fatalError("Made in code only") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            // After SwiftUI's update, in which this is called: a view's state can't change during it.
            Task { whenInWindow() }
        }
    }
}
#endif
