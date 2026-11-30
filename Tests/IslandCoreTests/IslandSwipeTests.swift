import Testing
@testable import IslandCore

@Suite("Gestes sur l'île")
struct IslandSwipeTests {
    @Test func recognizesEachDirectionOnce() {
        var swipe = IslandSwipe()
        #expect(swipe.feed(dx: -10, dy: 1, phase: .began) == nil)
        #expect(swipe.feed(dx: -20, dy: 2, phase: .changed) == nil)
        #expect(swipe.feed(dx: -15, dy: 0, phase: .changed) == .left)
        // Les doigts continuent : pas de second geste dans le même glissement.
        #expect(swipe.feed(dx: -80, dy: 0, phase: .changed) == nil)
        #expect(swipe.feed(dx: 0, dy: 0, phase: .ended) == nil)

        #expect(swipe.feed(dx: 40, dy: 0, phase: .began) == .right)
        _ = swipe.feed(dx: 0, dy: 0, phase: .ended)
        #expect(swipe.feed(dx: 2, dy: 50, phase: .began) == .down)
        _ = swipe.feed(dx: 0, dy: 0, phase: .ended)
        #expect(swipe.feed(dx: 0, dy: -50, phase: .began) == .up)
    }

    @Test func ignoresDiagonalsAndSmallMoves() {
        var swipe = IslandSwipe()
        #expect(swipe.feed(dx: 30, dy: 0, phase: .began) == nil)
        _ = swipe.feed(dx: 0, dy: 0, phase: .ended)
        #expect(swipe.feed(dx: 50, dy: 45, phase: .began) == nil)
    }

    @Test func newGestureStartsFromZero() {
        var swipe = IslandSwipe()
        _ = swipe.feed(dx: 30, dy: 0, phase: .began)
        // Doigts levés sans geste, puis nouveau glissement : l'ancien mouvement ne compte plus.
        _ = swipe.feed(dx: 0, dy: 0, phase: .ended)
        #expect(swipe.feed(dx: 10, dy: 0, phase: .began) == nil)
    }

    @Test func naturalScrollingFollowsTheFingers() {
        #expect(IslandSwipe.fingerDelta(scrollX: 5, scrollY: -3, natural: true) == (5, -3))
        #expect(IslandSwipe.fingerDelta(scrollX: 5, scrollY: -3, natural: false) == (-5, 3))
    }
}
