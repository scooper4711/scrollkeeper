#if os(macOS)
import AppKit

extension NSTableView {
    /// Tells a table with single lines in all its cells that its rows are equally high.
    ///
    /// SwiftUI lets each row of a `Table` find its own height, and AppKit then keeps every row that has shown. Taking
    /// such a table away means taking away each of its cells: 17 seconds after a scroll through 2,300 titles, on macOS
    /// 27.3 (#226). With one height it keeps the rows around the visible ones only, and it takes 0.3 seconds.
    ///
    /// Rows higher than the table's own height, as with a larger font, are left as they are, or they would be cut. If
    /// SwiftUI ever sets its own way again, nothing breaks: a sort after a long scroll is slow again.
    func useOneRowHeight() {
        guard usesAutomaticRowHeights, numberOfRows > 0, rect(ofRow: 0).height <= rowHeight else { return }
        usesAutomaticRowHeights = false
    }
}
#endif
