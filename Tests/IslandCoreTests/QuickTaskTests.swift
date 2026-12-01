import Foundation
import Testing
@testable import IslandCore

@Suite("Ajout rapide dans l'Inbox")
struct QuickTaskTests {
    let cal = Calendar.current

    @Test func plainTaskHasNoDueDate() throws {
        let t = try #require(QuickTask.parse("  acheter du pain "))
        #expect(t.title == "Acheter du pain")
        #expect(t.due == nil)
        #expect(QuickTask.parse("   ") == nil)
    }

    @Test func dateAndTimeAreTakenOutOfTheTitle() throws {
        let now = Date()
        let t = try #require(QuickTask.parse("Appeler Marie demain à 14h"))
        #expect(t.title == "Appeler Marie")
        #expect(t.hasTime)
        let due = try #require(t.due)
        #expect(cal.isDate(due, inSameDayAs: try #require(cal.date(byAdding: .day, value: 1, to: now))))
        #expect(cal.component(.hour, from: due) == 14)
    }

    @Test func dayWithoutTimeIsAllDay() throws {
        let t = try #require(QuickTask.parse("Rendre le devoir de finance vendredi"))
        #expect(t.title == "Rendre le devoir de finance")
        #expect(!t.hasTime)
        #expect(cal.component(.weekday, from: try #require(t.due)) == 6)
    }

    @Test func connectorsAroundTheDateGoAway() throws {
        #expect(try #require(QuickTask.parse("Réviser le 12 décembre à 9h30")).title == "Réviser")
        #expect(try #require(QuickTask.parse("Mail à Eric lundi prochain")).title == "Mail à Eric")
        #expect(try #require(QuickTask.parse("ce soir appeler maman")).hasTime)
    }

    @Test func dateAloneKeepsTheText() throws {
        let t = try #require(QuickTask.parse("demain"))
        #expect(t.title == "Demain")
        #expect(t.due == nil)
    }
}
