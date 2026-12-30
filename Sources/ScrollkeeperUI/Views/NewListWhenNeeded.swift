import ScrollkeeperKit
import SwiftUI

/// Shows the Mac's list or table, and makes it a new one when the store asks for it, scrolled to the chosen title.
///
/// Moving the few titles a search left back among all the others, or sorting them all, AppKit works through every row
/// between them: ten seconds for a list of 2,000 titles, minutes for a table (#226). A new one only makes the rows
/// that show. For one frame there is none: with a new `.id` instead, SwiftUI gives the titles to the old one first.
struct NewListWhenNeeded<Titles: View>: View {
    @Environment(LibraryStore.self) private var store
    let selection: LibraryTitle.ID?
    /// Makes the list or the table. Reads the titles from the store only here, so that no old one hears of them.
    @ViewBuilder let titles: ([LibraryTitle]) -> Titles
    /// The store's `listNumber` that the list on screen was made for.
    @State private var shownNumber: Int?

    var body: some View {
        #if os(macOS)
        ScrollViewReader { reader in
            if shownNumber == store.listNumber {
                titles(store.visibleItems).task { await showSelection(with: reader) }
            } else {
                Color.clear.task(id: store.listNumber) { await showNewList() }
            }
        }
        #else
        titles(store.visibleItems)
        #endif
    }

    /// Waits until the window has been drawn without a list. Set at once, SwiftUI would take both steps together and
    /// keep the old list.
    private func showNewList() async {
        try? await Task.sleep(for: .milliseconds(20))
        guard !Task.isCancelled else { return }
        shownNumber = store.listNumber
    }

    /// A list only estimates the heights of rows that haven't shown, so the row can move while the rows around it are
    /// laid out: it is scrolled to again until they have settled. A table doesn't scroll for this.
    private func showSelection(with reader: ScrollViewProxy) async {
        guard let selection else { return }
        let passes = 6
        for _ in 0..<passes {
            guard !Task.isCancelled else { return }
            reader.scrollTo(selection)
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
