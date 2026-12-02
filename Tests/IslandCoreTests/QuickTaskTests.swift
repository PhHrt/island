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

    @Test func englishDatesAndTimes() throws {
        let call = try #require(QuickTask.parse("Call Mary tomorrow at 2pm"))
        #expect(call.title == "Call Mary")
        #expect(call.hasTime)
        #expect(cal.component(.hour, from: try #require(call.due)) == 14)
        #expect(try #require(QuickTask.parse("Send report by Friday")).title == "Send report")
        #expect(try #require(QuickTask.parse("Pay rent on December 12")).title == "Pay rent")
        let lunch = try #require(QuickTask.parse("Lunch with Tom at noon"))
        #expect(lunch.title == "Lunch with Tom")
        #expect(lunch.hasTime)
        #expect(try #require(QuickTask.parse("Gym tonight")).hasTime)
    }

    @Test func deadlineIsTheEndOfAPeriod() throws {
        // « before Dec 20 » : macOS rend une période qui part de maintenant ; l'échéance est le 20.
        let t = try #require(QuickTask.parse("Submit essay before Dec 20 at 5:30pm"))
        #expect(t.title == "Submit essay")
        let due = try #require(t.due)
        #expect(cal.component(.day, from: due) == 20)
        #expect(cal.component(.hour, from: due) == 17)
        #expect(cal.component(.minute, from: due) == 30)
    }

    @Test func relativeDatesInBothLanguages() throws {
        // Mercredi 2 décembre 2026, 16 h 50.
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 16, minute: 50)))
        let inHours = try #require(QuickTask.parse("Meeting in 2 hours", now: now))
        #expect(inHours.title == "Meeting")
        #expect(inHours.hasTime)
        #expect(inHours.due == now.addingTimeInterval(2 * 3600))
        #expect(try #require(QuickTask.parse("Réunion dans 2 heures", now: now)).due == now.addingTimeInterval(2 * 3600))

        let week = try #require(QuickTask.parse("Read chapter 3 in a week", now: now))
        #expect(week.title == "Read chapter 3")
        #expect(cal.component(.day, from: try #require(week.due)) == 9)
        #expect(!week.hasTime)

        for text in ["Book flight next week", "Réserver le vol la semaine prochaine"] {
            let t = try #require(QuickTask.parse(text, now: now))
            let due = try #require(t.due)
            #expect(cal.component(.weekday, from: due) == 2)
            #expect(cal.component(.day, from: due) == 7)
        }

        let fifteenth = try #require(QuickTask.parse("Call mom on the 15th", now: now))
        #expect(fifteenth.title == "Call mom")
        #expect(cal.component(.day, from: try #require(fifteenth.due)) == 15)
        let quinze = try #require(QuickTask.parse("Appeler maman le 15", now: now))
        #expect(quinze.title == "Appeler maman")
        #expect(cal.component(.day, from: try #require(quinze.due)) == 15)
        // Le 1er est passé : c'est celui de janvier.
        #expect(cal.component(.month, from: try #require(QuickTask.parse("Pay rent on the 1st", now: now)?.due)) == 1)
    }

    @Test func numbersThatAreNotDatesStayInTheTitle() throws {
        let t = try #require(QuickTask.parse("Rappeler le 06 12 34 56 78"))
        #expect(t.due == nil)
        #expect(t.title == "Rappeler le 06 12 34 56 78")
    }
}
