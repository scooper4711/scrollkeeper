import ScrollkeeperKit
import SwiftUI

/// The library as sortable columns. The sort order chosen here also orders the other views.
struct TitleTableView: View {
    @Environment(LibraryStore.self) private var store
    @Binding var selection: LibraryTitle.ID?
    @State private var preview = PreviewRequest()
    /// Above the table, so that a new one takes over the widths the user gave the old one.
    @State private var columns = TableColumnCustomization<LibraryTitle>()

    private typealias Order = KeyPathComparator<LibraryTitle>
    private typealias Column = TableColumn<LibraryTitle, Order, Text, Text>

    var body: some View {
        content
            .quickPreview($preview)
    }

    @ViewBuilder private var content: some View {
        #if os(macOS)
        // The Mac shows each cell on one line, whatever its text.
        NewListWhenNeeded(selection: selection) { titles in
            table(of: titles).background(TableBehind { $0.useOneRowHeight() })
        }
        #else
        // An iPad held upright is narrower than the columns need; the table keeps its width and
        // scrolls sideways instead of squeezing the title off the edge.
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                NewListWhenNeeded(selection: selection) { table(of: $0) }
                    .frame(width: max(Self.fullWidth, geometry.size.width), height: geometry.size.height)
            }
        }
        #endif
    }

    private static let fullWidth: CGFloat = 1180

    private func table(of titles: [LibraryTitle]) -> some View {
        @Bindable var store = store
        // A table takes at most ten columns directly, so they are given in two groups. Only their widths are the
        // user's to change, and no column can be hidden or moved.
        return Table(titles, selection: $selection, sortOrder: $store.sortOrder, columnCustomization: $columns) {
            bookColumns
            detailColumns
        }
        .contextMenu(forSelectionType: LibraryTitle.ID.self) { chosen in
            if let item = store.item(id: chosen.first) {
                QuickActionMenuItems(item: item) { QuickOpen.open($0, in: store, preview: &preview) }
            }
        }
    }

    @TableColumnBuilder<LibraryTitle, Order>
    private var bookColumns: some TableColumnContent<LibraryTitle, Order> {
        Group {
            Column("Title", value: \LibraryTitle.titleSortKey) { (item: LibraryTitle) in Text(item.title) }
                .width(min: 220, ideal: 340)
                .customizationID("Title")
            Column("Author", value: \LibraryTitle.author) { (item: LibraryTitle) in Text(item.author) }
                .width(min: 80, ideal: 140)
                .customizationID("Author")
            Column("Type", value: \LibraryTitle.productLineLabel) { (item: LibraryTitle) in
                Text(item.productLineLabel)
            }
            .width(min: 80, ideal: 120)
            .customizationID("Type")
            Column("Game", value: \LibraryTitle.gameSystemLabel) { (item: LibraryTitle) in
                Text(item.gameSystemLabel)
            }
            .width(min: 80, ideal: 105)
            .customizationID("Game")
            Column("Series", value: \LibraryTitle.series) { (item: LibraryTitle) in Text(item.series) }
                .width(min: 70, ideal: 140)
                .customizationID("Series")
        }
        .disabledCustomizationBehavior([.reorder, .visibility])
    }

    @TableColumnBuilder<LibraryTitle, Order>
    private var detailColumns: some TableColumnContent<LibraryTitle, Order> {
        Group {
            Column("No.", value: \LibraryTitle.numberSortKey) { (item: LibraryTitle) in
                Text(item.classification.number.map(String.init) ?? "").monospacedDigit()
            }
            .width(40)
            .customizationID("No.")
            Column("Level", value: \LibraryTitle.levelSortKey) { (item: LibraryTitle) in
                Text(item.classification.levelLabel).monospacedDigit()
            }
            .width(48)
            .customizationID("Level")
            Column("Pages", value: \LibraryTitle.pageCount) { (item: LibraryTitle) in
                Text(item.pageCount > 0 ? String(item.pageCount) : "").monospacedDigit()
            }
            .width(48)
            .customizationID("Pages")
            Column("Formats", value: \LibraryTitle.formatsLabel) { (item: LibraryTitle) in
                Text(item.formatsLabel)
            }
            .width(min: 50, ideal: 70)
            .customizationID("Formats")
            Column("Added", value: \LibraryTitle.dateAdded) { (item: LibraryTitle) in
                Text(Self.addedLabel(item)).monospacedDigit()
            }
            .width(min: 70, ideal: 86)
            .customizationID("Added")
            Column("Tags", value: \LibraryTitle.tagsLabel) { (item: LibraryTitle) in Text(item.tagsLabel) }
                .width(min: 60, ideal: 110)
                .customizationID("Tags")
        }
        .disabledCustomizationBehavior([.reorder, .visibility])
    }

    private static func addedLabel(_ item: LibraryTitle) -> String {
        item.dateAdded == .distantPast ? "" : item.dateAdded.formatted(date: .numeric, time: .omitted)
    }
}
