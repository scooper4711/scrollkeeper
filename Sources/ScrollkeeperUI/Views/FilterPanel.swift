import ScrollkeeperKit
import SwiftUI

/// Toolbar button that opens the filters, which apply on top of the sidebar scope. A panel rather than a menu: iOS
/// closed the menu after every choice (#163), and the Mac's menus always close.
struct FilterButton: View {
    @Environment(LibraryStore.self) private var store
    /// Changes when the button should draw attention to itself.
    let pulse: Int
    /// Whether the panel is a sheet, as on an iPhone, rather than a popover.
    let showsSheet: Bool
    @State private var showsPanel = false

    var body: some View {
        let count = store.query.activeFilters.count
        let spokenName = count > 0 ? "Filter, \(count) on" : "Filter"
        Button {
            showsPanel.toggle()
        } label: {
            Label {
                // The toolbar takes the button's spoken name from this text, not from the button.
                Text("Filter").accessibilityLabel(spokenName)
            } icon: {
                Image(systemName: count > 0
                    ? "line.3.horizontal.decrease.circle.fill"
                    : "line.3.horizontal.decrease.circle")
            }
            .symbolEffect(.pulse, options: .repeat(3), value: pulse)
            .foregroundStyle(count > 0 ? Color.accentColor : Color.primary)
        }
        .accessibilityLabel(spokenName)
        .accessibilityIdentifier("filter-button")
        .help("Filter by store, game, type, format, level or download state")
        // An iPad window made narrow changes the form: close, rather than leave a button that seems dead.
        .onChange(of: showsSheet) { showsPanel = false }
        // A sheet of its own: a large iPhone on its side keeps a popover, squeezed to a strip.
        .sheet(isPresented: isShowing(asSheet: true)) { FilterSheet().environment(store) }
        .popover(isPresented: isShowing(asSheet: false), arrowEdge: .bottom) {
            // An ideal height, so a low screen or window can shrink the panel and its list scrolls.
            FilterPanel().frame(width: 320).frame(idealHeight: 640, maxHeight: 640).environment(store)
        }
    }

    /// Whether the panel is open in this form, the sheet or the popover.
    private func isShowing(asSheet: Bool) -> Binding<Bool> {
        Binding { showsPanel && showsSheet == asSheet } set: { showsPanel = $0 }
    }
}

/// The panel as an iPhone shows it: a sheet with a title and Done.
private struct FilterSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FilterPanel()
                .navigationTitle("Filters")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A row for each filter, which opens to its values. One is open at a time, so the panel stays short.
struct FilterPanel: View {
    @Environment(LibraryStore.self) private var store
    @State private var openFilter: String?
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var heightClass
    #endif

    var body: some View {
        ScrollViewReader { reader in
            filters.onChange(of: openFilter) {
                // An iPhone on its side is so low that the values of a filter would open out of sight.
                if isLow, let openFilter {
                    withAnimation { reader.scrollTo(openFilter, anchor: .top) }
                }
            }
        }
    }

    private var isLow: Bool {
        #if os(iOS)
        heightClass == .compact
        #else
        false
        #endif
    }

    private var filters: some View {
        @Bindable var store = store
        return List {
            if store.showsSourceFilter {
                FilterValues(name: "Store", values: store.listedSources, chosen: $store.query.sources,
                             openFilter: $openFilter) { $0.label }
            }
            FilterValues(name: "Game", values: store.allGameSystems, chosen: $store.query.gameSystems,
                         openFilter: $openFilter) { $0.label }
            FilterValues(name: "Type", values: ProductLine.allCases, chosen: $store.query.productLines,
                         openFilter: $openFilter) { $0.label }
            FilterValues(name: "Format", values: store.facets.formats, chosen: $store.query.formats,
                         openFilter: $openFilter) { $0 }
            FilterValues(name: "Level", values: Array(1...20), chosen: $store.query.levels,
                         openFilter: $openFilter) { "Level \($0)" }
            FilterValues(name: "Downloads", values: DownloadFilter.allCases, chosen: $store.query.downloadStates,
                         openFilter: $openFilter) { $0.label }
        }
        .listStyle(.plain)
        // An iPhone can cut the list right between two rows, which hides that it goes on.
        .scrollIndicatorsFlash(trigger: openFilter)
        .accessibilityIdentifier("filter-panel")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Clear Filters") { store.query.clearFilters() }
                .disabled(!store.query.hasFilters)
                .accessibilityIdentifier("filter-panel-clear")
                .frame(maxWidth: .infinity)
                .padding(10)
                .background(.bar)
        }
    }
}

/// One filter: a row with its name and what is chosen, and under it, when open, its values with a check mark on each
/// chosen one. "Any" at the top clears just this filter. It knows nothing of the library, so another app can use it.
private struct FilterValues<Value: Hashable>: View {
    let name: String
    let values: [Value]
    @Binding var chosen: Set<Value>
    @Binding var openFilter: String?
    let label: (Value) -> String

    var body: some View {
        let isOpen = openFilter == name
        Button {
            withAnimation { openFilter = isOpen ? nil : name }
        } label: {
            HStack {
                Text(name).fontWeight(.semibold)
                Spacer()
                Text(LibraryQuery.choiceLabel(chosen.map(label)))
                    .foregroundStyle(chosen.isEmpty ? Color.secondary : Color.accentColor)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(name)
        .accessibilityLabel(name)
        .accessibilityValue(LibraryQuery.choiceLabel(chosen.map(label)))
        .accessibilityHint(isOpen ? "Hides the choices" : "Shows the choices")
        if isOpen {
            choice("Any", isChosen: chosen.isEmpty) { chosen = [] }
            ForEach(values, id: \.self) { value in
                choice(label(value), isChosen: chosen.contains(value)) {
                    if chosen.remove(value) == nil { chosen.insert(value) }
                }
            }
        }
    }

    private func choice(_ text: String, isChosen: Bool, choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            HStack {
                Text(text)
                Spacer()
                if isChosen {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
            .padding(.leading, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// Says which filters are on while any is, above the titles, since the button alone can't.
struct ActiveFiltersBar: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        if store.query.hasFilters {
            HStack {
                Text(store.query.activeFilters.joined(separator: " · "))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("active-filters")
                Spacer()
                Button("Clear Filters") { store.query.clearFilters() }
                    .buttonStyle(.borderless)
                    .fixedSize()
                    .accessibilityIdentifier("active-filters-clear")
            }
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }
}
