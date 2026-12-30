import ScrollkeeperKit
import SwiftUI

/// Makes the Mac's list or table a new one when the store asks for it, and scrolls that to the chosen title.
///
/// Moving the few titles a search left back among all the others, AppKit works through every row between them: ten
/// seconds for a list of 2,000 titles, minutes for a table (#226). A new one only makes the rows that show.
struct NewListWhenNeeded: ViewModifier {
    @Environment(LibraryStore.self) private var store
    let selection: LibraryTitle.ID?
    private static let scrollPasses = 6

    func body(content: Content) -> some View {
        #if os(macOS)
        ScrollViewReader { reader in
            content
                .id(store.listNumber)
                .task(id: store.listNumber) { await showSelection(with: reader) }
        }
        #else
        content
        #endif
    }

    /// A list only estimates the heights of rows that haven't shown, so the row can move while the rows around it are
    /// laid out: it is scrolled to again until they have settled.
    private func showSelection(with reader: ScrollViewProxy) async {
        guard let selection else { return }
        for _ in 0..<Self.scrollPasses {
            guard !Task.isCancelled else { return }
            reader.scrollTo(selection)
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
