import ScrollkeeperKit
import SwiftUI

/// Scrolls to the first title when the user searches, filters or chooses something in the sidebar.
///
/// SwiftUI keeps the titles on screen where they were scrolled to, so a search made far down would open below its first
/// matches (#235). Listens to what the user asks for, never to the titles: a sync that adds some moves nothing.
/// Asking for everything again moves nothing either: the covers, and the lists on iPhone and iPad, stay where they are.
/// The Mac's list shows the chosen title then, and so it does for a filter that brings titles back, since only the Mac
/// makes a new list for those (`NewListWhenNeeded`), which would otherwise be at its top.
struct StartsAtFirstTitle: ViewModifier {
    @Environment(LibraryStore.self) private var store
    let scrollTo: @MainActor (LibraryTitle.ID) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: store.query) {
            guard store.query != LibraryQuery(), let first = store.visibleItems.first else { return }
            scrollTo(first.id)
        }
    }
}
