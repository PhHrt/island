import Testing
@testable import IslandCore

@Suite("Raccourcis Apple")
struct ShortcutsTests {
    @Test func parsesStoredNames() {
        #expect(IslandShortcuts.parse("") == [])
        #expect(IslandShortcuts.parse(" Lampe \n\nLampe\nPrendre une pause\n") == ["Lampe", "Prendre une pause"])
        let many = (1...9).map { "R\($0)" }.joined(separator: "\n")
        #expect(IslandShortcuts.parse(many).count == IslandShortcuts.maxCount)
        #expect(IslandShortcuts.parse(IslandShortcuts.serialize(["A", "B"])) == ["A", "B"])
    }

    @Test func togglesUpToTheLimit() {
        #expect(IslandShortcuts.toggling("A", in: []) == ["A"])
        #expect(IslandShortcuts.toggling("A", in: ["A", "B"]) == ["B"])
        let full = (1...6).map { "R\($0)" }
        #expect(IslandShortcuts.toggling("X", in: full) == full)
    }

    @Test func movesOneStep() {
        #expect(IslandShortcuts.moving("B", by: -1, in: ["A", "B", "C"]) == ["B", "A", "C"])
        #expect(IslandShortcuts.moving("A", by: -1, in: ["A", "B"]) == ["A", "B"])
    }

    @Test func parsesShortcutsListOutput() {
        #expect(IslandShortcuts.parseList("Lampe\nFonds d’écrans \n\nSi\n") == ["Lampe", "Fonds d’écrans", "Si"])
    }

    @Test func guessesASymbol() {
        #expect(IslandShortcuts.symbol(for: "Lampe -") == "lightbulb.fill")
        #expect(IslandShortcuts.symbol(for: "Fonds d’écrans") == "photo.on.rectangle")
        #expect(IslandShortcuts.symbol(for: "Envoyer la dernière image par SMS") == "photo")
        #expect(IslandShortcuts.symbol(for: "Prendre une pause") == "cup.and.saucer.fill")
        #expect(IslandShortcuts.symbol(for: "Lancer un scénario") == "house.fill")
        #expect(IslandShortcuts.symbol(for: "Si") == "bolt.fill")
    }
}
