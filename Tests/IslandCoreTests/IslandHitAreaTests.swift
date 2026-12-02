import CoreGraphics
import Testing
@testable import IslandCore

@Suite("Survol de l'encoche")
struct IslandHitAreaTests {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test func pointerPushedToTheTopEdgeIsInside() {
        // Encoche de 200 × 32 au repos ; souris collée en haut, au milieu.
        let r = IslandHitArea.rect(screen: screen, width: 220, height: 32, state: .idle)
        #expect(r.contains(CGPoint(x: 756, y: 982)))
        #expect(r.contains(CGPoint(x: 756, y: 981.5)))
        // Bas de l'encoche, et juste à côté d'elle : encore dedans au repos.
        #expect(r.contains(CGPoint(x: 756, y: 982 - 38)))
        #expect(r.contains(CGPoint(x: 756 + 110 + 6, y: 975)))
    }

    @Test func farAwayIsOutside() {
        let r = IslandHitArea.rect(screen: screen, width: 220, height: 32, state: .idle)
        #expect(!r.contains(CGPoint(x: 756, y: 900)))
        #expect(!r.contains(CGPoint(x: 400, y: 980)))
    }

    @Test func expandedIslandKeepsItsMargin() {
        let r = IslandHitArea.rect(screen: screen, width: 852, height: 260, state: .expanded)
        #expect(r.minY == CGFloat(982 - 260 - 12))
        #expect(r.maxY == 986)
        #expect(r.width == CGFloat(852 + 24))
        #expect(IslandHitArea.rect(screen: .zero, width: 10, height: 10, state: .idle) == .zero)
    }
}
