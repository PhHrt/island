import Testing
@testable import IslandCore

@Suite("Volume et luminosité")
struct LevelHUDTests {
    @Test func symbolsAndLabels() {
        #expect(LevelHUD(kind: .volume, level: 0).symbol == "speaker.slash.fill")
        #expect(LevelHUD(kind: .volume, level: 0.2).symbol == "speaker.wave.1.fill")
        #expect(LevelHUD(kind: .volume, level: 0.5).symbol == "speaker.wave.2.fill")
        #expect(LevelHUD(kind: .volume, level: 0.9).symbol == "speaker.wave.3.fill")
        #expect(LevelHUD(kind: .volume, level: 0.9, muted: true).symbol == "speaker.slash.fill")
        #expect(LevelHUD(kind: .volume, level: 0.9, muted: true).label == "Muet")
        #expect(LevelHUD(kind: .brightness, level: 0.3).symbol == "sun.min.fill")
        #expect(LevelHUD(kind: .brightness, level: 0.625).label == "63 %")
        #expect(LevelHUD(kind: .brightness, level: 1.4).level == 1)
    }

    @Test func showsOnlyRealChanges() {
        var w = LevelWatcher()
        var shown: [Bool] = []
        shown.append(w.update(level: 0.5))                // première lecture
        shown.append(w.update(level: 0.5))                // rien n'a bougé
        shown.append(w.update(level: 0.502))              // variation infime
        shown.append(w.update(level: 0.5625))             // une touche de volume
        shown.append(w.update(level: 0.5625, muted: true))
        w.reset()
        shown.append(w.update(level: 0.1))                // nouvelle sortie : pas d'affichage
        shown.append(w.update(level: 0.2))
        #expect(shown == [false, false, false, true, true, false, true])
    }
}
