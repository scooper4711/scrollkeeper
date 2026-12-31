import ScrollkeeperKit
import SwiftUI

/// The library as a list with small covers.
struct TitleListView: View {
    @Environment(LibraryStore.self) private var store
    @Binding var selection: LibraryTitle.ID?
    @State private var latestBeginnings = LatestBeginnings()

    var body: some View {
        // Of the whole library, not of what a search left: a title looks the same during a search.
        let beginnings = latestBeginnings.beginnings(in: store.items)
        NewListWhenNeeded(selection: selection) { titles in
            List(titles, selection: $selection) { item in
                TitleRow(item: item, parts: beginnings.parts(of: item.title))
            }
            #if os(macOS)
            .listStyle(.inset(alternatesRowBackgrounds: true))
            #else
            .listStyle(.plain)
            #endif
        }
    }
}

/// Keeps the shared beginnings until the library changes. They are ready when the first row is made, so no row
/// changes its look or height after it shows.
@MainActor
final class LatestBeginnings {
    private(set) var items: [LibraryTitle] = []
    private var latest = SharedBeginnings(titles: [])
    /// How often they were worked out, for the tests.
    private(set) var count = 0

    func beginnings(in items: [LibraryTitle]) -> SharedBeginnings {
        // Kept also when it is equal: the next time it is the same array, which Swift sees without comparing titles.
        defer { self.items = items }
        guard items != self.items else { return latest }
        latest = SharedBeginnings(titles: items.map(\.title))
        count += 1
        return latest
    }
}

private struct TitleRow: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize
    let item: LibraryTitle
    /// The title in two, when many titles share its beginning.
    let parts: SharedBeginnings.Parts?
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(item: item)
                .frame(width: 42, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                if let parts {
                    Text(parts.beginning)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(isLargeText ? nil : 1)
                        // The title below is read with it.
                        .accessibilityHidden(true)
                }
                Text(parts?.rest ?? item.title)
                    .lineLimit(isLargeText ? nil : 2)
                    .accessibilityLabel(item.title)
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if isHovered {
                QuickActionButtons(item: item)
            }
            if !item.tags.isEmpty {
                Text(item.tagsLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(item.formatsLabel)
                .font(.caption)
                .foregroundStyle(.secondary)
            Image(systemName: isOutdated ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.down.circle.fill")
                .foregroundStyle(isOutdated ? .orange : .green)
                .opacity(store.downloadedItemIDs.contains(item.id) ? 1 : 0)
                .help(store.downloadNote(for: item) ?? "")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .modifier(QuickActionMenu(item: item))
    }

    /// Two lines of the accessibility sizes hold only a word or two.
    private var isLargeText: Bool { textSize.isAccessibilitySize }

    private var isOutdated: Bool { store.outdatedItemIDs.contains(item.id) }

    private var details: String {
        let level = item.classification.levelLabel.isEmpty ? "" : "Level \(item.classification.levelLabel)"
        let parts = [item.classification.gameSystem.label, item.subtitle, level]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
