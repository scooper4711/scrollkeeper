import SwiftUI

/// The space around a small icon that reacts to a finger too, on iPad and iPhone: Apple asks for 44 by 44 points
/// (#205). It never reaches over another control, so each button has its own, up to its neighbors. The icons look the
/// same. The numbers are measured from those neighbors: after a change next to one of these buttons, measure again,
/// since no test notices an overlap.
enum FingerRoom {
    /// The "…" of a download: Share is 8 points before it, the pane's edge 16 after it.
    static let downloadOptions = EdgeInsets(top: 12, leading: 8, bottom: 12, trailing: 16)
    /// The tag menu: the text field is 6 points before it.
    static let tagMenu = EdgeInsets(top: 11, leading: 6, bottom: 11, trailing: 16)
    /// The pencil beside Game: the Type menu is right above it, so the room goes down, over the text of the next fact.
    static let typeGame = EdgeInsets(top: 4, leading: 5, bottom: 24, trailing: 23)
    /// The x of a tag: tags are 6 points apart, so it can't be 44 points high.
    static let removeTag = EdgeInsets(top: 6, leading: 4, bottom: 6, trailing: 11)
    /// The x of a row in Downloads, whose edges are 12 points away.
    static let downloadRow = EdgeInsets(top: 14, leading: 15, bottom: 14, trailing: 12)
}

extension View {
    /// For the icon in the button: makes the room part of the button.
    @ViewBuilder
    func fingerRoom(_ room: EdgeInsets) -> some View {
        #if os(macOS)
        self
        #else
        padding(room).contentShape(Rectangle())
        #endif
    }

    /// For the button itself: keeps the layout as if the room weren't there.
    @ViewBuilder
    func overlappingRoom(_ room: EdgeInsets) -> some View {
        #if os(macOS)
        self
        #else
        padding(EdgeInsets(top: -room.top, leading: -room.leading, bottom: -room.bottom, trailing: -room.trailing))
        #endif
    }
}
