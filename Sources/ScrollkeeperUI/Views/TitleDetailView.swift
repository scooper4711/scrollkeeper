import AppNotices
import ScrollkeeperKit
import SwiftUI

/// Everything about the selected title: cover, facts, summary, editions and tags.
struct TitleDetailView: View {
    @Environment(LibraryStore.self) private var store
    let item: LibraryTitle?

    var body: some View {
        if let item {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header(item)
                    FactsGrid(item: item)
                    section("Downloads") {
                        ForEach(item.editions) { edition in
                            EditionRow(item: item, edition: edition)
                            if edition.id != item.editions.last?.id {
                                Divider()
                            }
                        }
                    }
                    section("Tags") { TagEditor(item: item) }
                    if !item.metadata.summary.isEmpty {
                        section("Summary") {
                            Text(item.metadata.summary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(AboutInfo.contentCredit)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Looking at a title is the moment to learn whether its downloads are still current.
            .task(id: item.id) { store.checkForFileUpdates(of: item) }
        } else {
            ContentUnavailableView("No Title Selected", systemImage: "book.closed")
        }
    }

    private func header(_ item: LibraryTitle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CoverImage(item: item)
                .frame(maxWidth: .infinity, maxHeight: 300)
            Text(item.title)
                .font(.title3)
                .fontWeight(.semibold)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if let storeURL = item.metadata.storeURL {
                Link("View on paizo.com", destination: storeURL)
                    .font(.callout)
            }
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            content()
        }
    }
}

/// The classification and metadata of a title as label–value rows. Type and game can be changed.
private struct FactsGrid: View {
    @Environment(LibraryStore.self) private var store
    let item: LibraryTitle
    @State private var isNamingGame = false
    @State private var gameName = ""

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 4) {
            ChoiceRow(title: "Type", selection: productLine, values: ProductLine.allCases,
                      automatic: item.automaticClassification.productLine, label: \.label) { EmptyView() }
            ChoiceRow(title: "Game", selection: gameSystem, values: store.allGameSystems,
                      automatic: item.automaticClassification.gameSystem, label: \.label) {
                Button {
                    gameName = ""
                    isNamingGame = true
                } label: {
                    Image(systemName: "pencil").fingerRoom(FingerRoom.typeGame)
                }
                .buttonStyle(.borderless)
                .overlappingRoom(FingerRoom.typeGame)
                .accessibilityLabel("Type a Game")
                .help("Type the name of a game that isn't in the list")
            }
            ForEach(facts, id: \.label) { fact in
                GridRow {
                    Text(fact.label)
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                    Text(fact.value)
                        .textSelection(.enabled)
                }
            }
        }
        .font(.callout)
        .alert("Game", isPresented: $isNamingGame) {
            TextField("Name of the game", text: $gameName)
            Button("Set") { store.setGameSystem(named: gameName, for: item.id) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A game already in your library is matched whatever its capitals.")
        }
    }

    private var productLine: Binding<ProductLine> {
        Binding(get: { item.classification.productLine }, set: { store.setProductLine($0, for: item.id) })
    }

    private var gameSystem: Binding<GameSystem> {
        Binding(get: { item.classification.gameSystem }, set: { store.setGameSystem($0, for: item.id) })
    }

    private var facts: [(label: String, value: String)] {
        let classification = item.classification
        let added = item.dateAdded == .distantPast ? "" : item.dateAdded.formatted(date: .abbreviated, time: .omitted)
        let all: [(label: String, value: String)] = [
            ("Author", item.author),
            ("Series", [classification.series, classification.part].filter { !$0.isEmpty }.joined(separator: ", ")),
            ("Number", classification.number.map(String.init) ?? ""),
            ("Level", classification.levelLabel),
            ("Pages", item.pageCount > 0 ? String(item.pageCount) : ""),
            ("Category", item.metadata.categoryPath.joined(separator: " › ")),
            ("Formats", item.formatsLabel),
            ("Released", item.releasedLabel),
            ("Added", added),
            ("SKU", item.sku)
        ]
        return all.filter { !$0.value.isEmpty }
    }
}

/// A label and a menu of every value, the classifier's own marked, so choosing it again undoes the user's choice.
private struct ChoiceRow<Value: Hashable & Identifiable, Accessory: View>: View {
    let title: String
    let selection: Binding<Value>
    let values: [Value]
    let automatic: Value
    let label: KeyPath<Value, String>
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            HStack(spacing: 4) {
                choices
                    .help("Scrollkeeper picks this from the store's details. Choose another if it is wrong.")
                accessory()
            }
        }
    }

    private var picker: some View {
        Picker(title, selection: selection) {
            ForEach(values) { value in
                Text(name(of: value)).tag(value)
            }
        }
        .labelsHidden()
    }

    /// On iPad and iPhone a menu picker's own label gives the grid no width or baseline to lay it out by, so it
    /// wrapped and overlapped the rows above (#159). There the menu gets a one-line label of our own.
    @ViewBuilder private var choices: some View {
        #if os(iOS)
        Menu {
            picker.pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Text(name(of: selection.wrappedValue))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
            }
        }
        .accessibilityLabel(title)
        .accessibilityValue(name(of: selection.wrappedValue))
        #else
        picker.pickerStyle(.menu)
        #endif
    }

    private func name(of value: Value) -> String {
        value == automatic ? "\(value[keyPath: label]) (automatic)" : value[keyPath: label]
    }
}
