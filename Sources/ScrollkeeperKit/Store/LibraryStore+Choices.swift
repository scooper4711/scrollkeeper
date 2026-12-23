import Foundation

extension LibraryStore {
    /// Sets the game system of a title; nil goes back to the automatic one.
    public func setGameSystem(_ system: GameSystem?, for itemID: LibraryTitle.ID) {
        guard let item = item(id: itemID) else { return }
        var choice = item.choice
        choice.gameSystem = system == item.automaticClassification.gameSystem ? nil : system
        setChoice(choice, for: item)
    }

    /// Sets the game of a title to the one called `name`. A name that matches a game in the library, whatever its
    /// case or spacing, takes that game's spelling. An empty name changes nothing.
    public func setGameSystem(named name: String, for itemID: LibraryTitle.ID) {
        let typed = GameSystem.named(name)
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        setGameSystem(facets.gameSystems.keys.first { $0 == typed } ?? typed, for: itemID)
    }

    /// The games to choose from: the known ones and every other game in the library.
    public var allGameSystems: [GameSystem] { GameSystem.sorted(GameSystem.known + facets.gameSystems.keys) }

    /// Sets the type of a title; nil goes back to the automatic one.
    public func setProductLine(_ line: ProductLine?, for itemID: LibraryTitle.ID) {
        guard let item = item(id: itemID) else { return }
        var choice = item.choice
        choice.productLine = line == item.automaticClassification.productLine ? nil : line
        setChoice(choice, for: item)
    }

    private func setChoice(_ choice: ClassificationChoice, for item: LibraryTitle) {
        guard choice != item.choice, canChange(.choices) else { return }
        snapshot.choices[item.id] = choice.isEmpty ? nil : choice
        rebuildItems()
        let choices = snapshot.choices
        persist { try await $0.save(choices: choices) }
    }
}
