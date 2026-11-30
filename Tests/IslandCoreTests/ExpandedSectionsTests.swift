import Testing
@testable import IslandCore

@Suite("Ordre des blocs de l'île ouverte")
struct ExpandedSectionsTests {
    @Test func emptyGivesDefault() {
        #expect(ExpandedSection.order(from: "") == ExpandedSection.defaultOrder)
    }

    @Test func keepsStoredOrderAndAppendsMissing() {
        #expect(ExpandedSection.order(from: "agents, agenda") ==
                [.agents, .agenda, .music, .reminders, .shelf, .portal, .claudeUsage, .shortcuts])
    }

    @Test func ignoresUnknownAndDuplicates() {
        #expect(ExpandedSection.order(from: "shelf,inconnu,shelf,music") ==
                [.shelf, .music, .agenda, .reminders, .portal, .agents, .claudeUsage, .shortcuts])
    }

    @Test func roundTrip() {
        let order: [ExpandedSection] = [.portal, .music, .agents, .shortcuts, .claudeUsage, .agenda, .reminders, .shelf]
        #expect(ExpandedSection.order(from: ExpandedSection.serialize(order)) == order)
    }

    @Test func movesOneStepAndStopsAtEdges() {
        let d = ExpandedSection.defaultOrder
        #expect(ExpandedSection.moving(.agenda, by: -1, in: d).prefix(2) == [.agenda, .music])
        #expect(ExpandedSection.moving(.music, by: -1, in: d) == d)
        #expect(ExpandedSection.moving(.shortcuts, by: 1, in: d) == d)
    }
}
