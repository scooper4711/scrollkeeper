import ScrollkeeperKit
import SwiftUI

/// Says that the user's tags, or chosen types and games, can't be read, and offers to start over (#169).
struct UnreadableFilesAlert: ViewModifier {
    @Environment(LibraryStore.self) private var store
    /// False where another view shows the alert: an iPhone's details are a sheet, which the window can't alert over.
    let isActive: Bool

    func body(content: Content) -> some View {
        content.alert("Scrollkeeper Can't Read Part of Your Library", isPresented: isShown) {
            // As the cancel button, or iOS adds a Cancel that does the same.
            Button("OK", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
            Button("Start Over", role: .destructive) {
                Task { await store.startOver() }
            }
        } message: {
            Text("""
            This version of Scrollkeeper can't read your saved \(names). Nothing has been deleted, but you can't \
            change them for now.

            First, check the App Store for an update to Scrollkeeper. A newer version may be able to read them.

            Start Over begins again without them. The earlier ones stay in a file Scrollkeeper no longer uses, so an \
            update won't bring them back.
            """)
        }
    }

    private var isShown: Binding<Bool> {
        Binding(get: { isActive && store.showsUnreadableNotice }, set: { store.showsUnreadableNotice = $0 })
    }

    private var names: String {
        UserDataFile.allCases.filter(store.unreadableFiles.contains).map { file in
            switch file {
            case .tags: "tags"
            case .choices: "types and games"
            }
        }.joined(separator: " and your saved ")
    }
}
