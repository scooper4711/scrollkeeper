import ScrollkeeperKit
import SwiftUI

/// Shows the Mac's list or table, and makes it a new one when the store asks for it, scrolled to the chosen title.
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

    var body: some View {
        #if os(macOS)
        ScrollViewReader { reader in
            if shownNumber == store.listNumber {
                titles(store.visibleItems).task { await showSelection(with: reader) }
            } else {
                EmptyMoment { shownNumber = store.listNumber }
                    .id(store.listNumber)
            }
        }
        #else
        titles(store.visibleItems)
        #endif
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

#if os(macOS)
/// Nothing, in the place of the list. Says when it is in the window, which is when the old list has left it. Without
/// waiting for that, SwiftUI takes both steps together and keeps the old list; a fixed time would only be a guess.
private struct EmptyMoment: NSViewRepresentable {
    let whenInWindow: @MainActor () -> Void

    func makeNSView(context _: Context) -> ArrivalView { ArrivalView(whenInWindow: whenInWindow) }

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
