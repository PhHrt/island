import Testing
@testable import IslandCore

@Suite("Touches de volume et de luminosité")
struct MediaKeysTests {
    /// data1 comme macOS le construit : code de touche en haut, état (0xA appui, 0xB relâche) et répétition en bas.
    func data1(_ code: Int, down: Bool, repeat r: Bool = false) -> Int {
        (code << 16) | ((down ? 0xA : 0xB) << 8) | (r ? 1 : 0)
    }

    @Test func decodesTheKeys() {
        #expect(MediaKey.decode(subtype: 8, data1: data1(0, down: true)) == .init(key: .volumeUp, isDown: true, isRepeat: false))
        #expect(MediaKey.decode(subtype: 8, data1: data1(1, down: false))?.key == .volumeDown)
        #expect(MediaKey.decode(subtype: 8, data1: data1(7, down: true))?.key == .mute)
        #expect(MediaKey.decode(subtype: 8, data1: data1(2, down: true, repeat: true))?.isRepeat == true)
        #expect(MediaKey.decode(subtype: 8, data1: data1(3, down: true))?.key == .brightnessDown)
        // Lecture / pause (16), autre sous-type : pas pour nous.
        #expect(MediaKey.decode(subtype: 8, data1: data1(16, down: true)) == nil)
        #expect(MediaKey.decode(subtype: 7, data1: data1(0, down: true)) == nil)
    }

    @Test func stepsLikeMacOS() {
        #expect(LevelStep.next(0.5, up: true, fine: false) == 0.5625)
        #expect(LevelStep.next(0.5, up: false, fine: false) == 0.4375)
        // Entre deux crans : on se cale sur le cran voisin.
        #expect(LevelStep.next(0.52, up: true, fine: false) == 0.5625)
        #expect(LevelStep.next(0.52, up: false, fine: false) == 0.5)
        // Quarts de cran avec ⌥⇧.
        #expect(LevelStep.next(0.5, up: true, fine: true) == 0.515625)
        // Niveau lu en Float, à peine au-dessus d'un cran : baisser descend bien d'un cran.
        #expect(LevelStep.next(Double(Float(0.93750006)), up: false, fine: false) == 0.875)
        #expect(LevelStep.next(Double(Float(0.93749994)), up: true, fine: false) == 1)
        // Bornes.
        #expect(LevelStep.next(1, up: true, fine: false) == 1)
        #expect(LevelStep.next(0.03, up: false, fine: false) == 0)
    }
}
