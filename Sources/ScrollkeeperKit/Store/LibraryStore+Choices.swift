import Foundation

extension LibraryStore {
    /// Sets the game system of a title; nil goes back to the automatic one.
    public func setGameSystem(_ system: GameSystem?, for itemID: LibraryTitle.ID) {
        guard let item = item(id: itemID) else { return }
        var choice = item.choice
        choice.gameSystem = system == item.automaticClassification.gameSystem ? nil : system
        setChoice(choice, for: item)
    }

    /// Sets the type of a title; nil goes back to the automatic one.
    public func setProductLine(_ line: ProductLine?, for itemID: LibraryTitle.ID) {
        guard let item = item(id: itemID) else { return }
        var choice = item.choice
        choice.productLine = line == item.automaticClassification.productLine ? nil : line
        setChoice(choice, for: item)
    }

    private func setChoice(_ choice: ClassificationChoice, for item: LibraryTitle) {
        guard choice != item.choice else { return }
        snapshot.choices[item.id] = choice.isEmpty ? nil : choice
        rebuildItems()
        let choices = snapshot.choices
        persist { try await $0.save(choices: choices) }
    }
}
