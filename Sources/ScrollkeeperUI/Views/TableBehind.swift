#if os(macOS)
import AppKit
import SwiftUI

/// Put behind a list or a table with `.background`: hands over the AppKit table in front of it, once both are in the
/// window. SwiftUI makes that table and gives no other way to it.
///
/// It takes only a table that covers all of its own area, so never one elsewhere in the window, such as the sidebar.
/// When it finds none, nothing happens.
struct TableBehind: NSViewRepresentable {
    let whenFound: @MainActor (NSTableView) -> Void

    func makeNSView(context _: Context) -> FinderView { FinderView(whenFound: whenFound) }

    func updateNSView(_: FinderView, context _: Context) { /* The table stays the same as long as this view does. */ }

    final class FinderView: NSView {
        private let whenFound: @MainActor (NSTableView) -> Void

        init(whenFound: @escaping @MainActor (NSTableView) -> Void) {
            self.whenFound = whenFound
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) { fatalError("Made in code only") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // After SwiftUI's update, in which this is called: the table may come into the window after this view.
            Task {
                window?.layoutIfNeeded()
                tableInFront.map(whenFound)
            }
        }

        private var tableInFront: NSTableView? {
            let area = convert(bounds, to: nil)
            guard !area.isEmpty else { return nil }
            return Self.tables(in: window?.contentView).first { table in
                guard let scrollView = table.enclosingScrollView else { return false }
                // A point more on each side: the two come here through different views, and may differ by a fraction.
                return scrollView.convert(scrollView.bounds, to: nil).insetBy(dx: -1, dy: -1).contains(area)
            }
        }

        private static func tables(in view: NSView?) -> [NSTableView] {
            guard let view else { return [] }
            return (view as? NSTableView).map { [$0] } ?? view.subviews.flatMap(tables)
        }
    }
}
#endif
