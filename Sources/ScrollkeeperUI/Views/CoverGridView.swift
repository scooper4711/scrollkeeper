import ScrollkeeperKit
import SwiftUI

/// The library as a grid of cover thumbnails.
struct CoverGridView: View {
    @Environment(LibraryStore.self) private var store
    @Binding var selection: LibraryTitle.ID?
    /// Clicking a cover takes the keyboard from the search field, so Space previews (`SpacePreview`).
    @FocusState private var isFocused: Bool
    @State private var position = ScrollPosition(idType: LibraryTitle.ID.self)

    private let columns = [GridItem(.adaptive(minimum: 140, maximum: 190), spacing: 18, alignment: .top)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(store.visibleItems) { item in
                    CoverCell(item: item, isSelected: selection == item.id) {
                        selection = item.id
                        isFocused = true
                    }
                }
            }
            .padding(18)
        }
        .scrollPosition($position)
        .modifier(StartsAtFirstTitle { _ in position.scrollTo(edge: .top) })
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
    }
}

private struct CoverCell: View {
    @Environment(LibraryStore.self) private var store
    let item: LibraryTitle
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 6) {
            CoverImage(item: item)
                .frame(height: 200)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topTrailing) { downloadedBadge }
                .overlay(alignment: .bottom) {
                    if isHovered {
                        QuickActionButtons(item: item)
                            .padding(.bottom, 8)
                    }
                }
            Text(item.title)
                .font(.callout)
                .lineLimit(3)
                .multilineTextAlignment(.center)
            Text(item.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(8)
        .background(isSelected ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(perform: select)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(item.subtitle)")
        .accessibilityValue(store.downloadNote(for: item) ?? "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, select)
        .modifier(QuickActionMenu(item: item))
        .help(item.title)
    }

    @ViewBuilder private var downloadedBadge: some View {
        if let note = store.downloadNote(for: item) {
            let isOutdated = store.outdatedItemIDs.contains(item.id)
            Image(systemName: isOutdated ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.down.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, isOutdated ? .orange : .green)
                .padding(4)
                .help(note)
        }
    }
}

extension LibraryStore {
    /// What the badge on a title means, for its tooltip and for VoiceOver. Nil without a download.
    func downloadNote(for item: LibraryTitle) -> String? {
        if outdatedItemIDs.contains(item.id) { return "Downloaded; Paizo has a newer version" }
        return downloadedItemIDs.contains(item.id) ? "Downloaded" : nil
    }
}

extension LibraryTitle {
    /// Type and series in one line, for cells and rows.
    var subtitle: String {
        let parts = [classification.productLine.label, classification.series, classification.part]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
