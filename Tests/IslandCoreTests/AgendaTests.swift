import Foundation
import Testing
@testable import IslandCore

@Suite("Agenda et Rappels")
struct AgendaTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }

    func at(_ h: Int, _ m: Int, day: Int = 30) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: h, minute: m))!
    }

    func event(_ id: String, _ h1: Int, _ m1: Int, _ h2: Int, _ m2: Int, allDay: Bool = false) -> AgendaEvent {
        AgendaEvent(id: id, title: id, start: at(h1, m1), end: at(h2, m2), isAllDay: allDay)
    }

    @Test func picksNextIgnoringAllDay() {
        let events = [event("férié", 0, 0, 23, 59, allDay: true), event("cours", 14, 0, 15, 30), event("réu", 16, 0, 17, 0)]
        #expect(Agenda.current(among: events, now: at(13, 0))?.id == "cours")
    }

    @Test func runningEventStaysUntilNextIsClose() {
        let events = [event("cours", 14, 0, 15, 30), event("réu", 15, 30, 16, 0)]
        #expect(Agenda.current(among: events, now: at(15, 0))?.id == "cours")
        #expect(Agenda.current(among: events, now: at(15, 26))?.id == "réu")
    }

    @Test func ignoresEventsBeyondHorizon() {
        let tomorrow = AgendaEvent(id: "demain", title: "demain", start: at(9, 0, day: 31), end: at(10, 0, day: 31))
        #expect(Agenda.current(among: [tomorrow], now: at(18, 0)) == nil)
        #expect(Agenda.current(among: [tomorrow], now: at(22, 0))?.id == "demain")
    }

    @Test func countdownWording() {
        let e = event("réu", 16, 0, 17, 0)
        #expect(Agenda.countdown(to: e, now: at(15, 52), calendar: cal) == "dans 8 min")
        #expect(Agenda.countdown(to: e, now: at(14, 55), calendar: cal) == "dans 1 h 05")
        #expect(Agenda.countdown(to: e, now: at(11, 0), calendar: cal) == "à 16:00")
        #expect(Agenda.countdown(to: e, now: at(16, 10), calendar: cal) == "en cours, fin 17:00")
        #expect(Agenda.countdown(to: e, now: at(15, 59).addingTimeInterval(30), calendar: cal) == "dans 1 min")
    }

    @Test func announcesOnceFiveMinutesBefore() {
        let e = event("réu", 16, 0, 17, 0)
        #expect(Agenda.toAnnounce(among: [e], now: at(15, 54), announced: []) == nil)
        #expect(Agenda.toAnnounce(among: [e], now: at(15, 56), announced: [])?.id == "réu")
        #expect(Agenda.toAnnounce(among: [e], now: at(15, 57), announced: [Agenda.announceKey(e)]) == nil)
        var moved = e
        moved.start = at(16, 30)
        #expect(Agenda.toAnnounce(among: [moved], now: at(16, 26), announced: [Agenda.announceKey(e)])?.id == "réu")
    }

    @Test func dueTodayOrdersOverdueThenTimedThenAllDay() {
        let tasks = [
            AgendaTask(id: "journée", title: "", due: at(0, 0), hasTime: false),
            AgendaTask(id: "18h", title: "", due: at(18, 0), hasTime: true),
            AgendaTask(id: "hier", title: "", due: at(0, 0, day: 29), hasTime: false),
            AgendaTask(id: "demain", title: "", due: at(9, 0, day: 31), hasTime: true),
            AgendaTask(id: "sans date", title: "", due: nil, hasTime: false),
            AgendaTask(id: "10h", title: "", due: at(10, 0), hasTime: true),
        ]
        let ids = Agenda.dueToday(tasks, now: at(12, 0), calendar: cal).map(\.id)
        #expect(ids == ["hier", "10h", "18h", "journée"])
    }

    @Test func overdue() {
        #expect(Agenda.isOverdue(AgendaTask(id: "a", title: "", due: at(10, 0), hasTime: true), now: at(12, 0), calendar: cal))
        #expect(!Agenda.isOverdue(AgendaTask(id: "b", title: "", due: at(0, 0), hasTime: false), now: at(12, 0), calendar: cal))
        #expect(Agenda.isOverdue(AgendaTask(id: "c", title: "", due: at(0, 0, day: 29), hasTime: false), now: at(12, 0), calendar: cal))
    }

    @Test func findsMeetingLinks() {
        #expect(MeetingLink.find(in: [nil, "Salle 2", "Rejoindre : https://meet.google.com/abc-defg-hij"])?.host == "meet.google.com")
        #expect(MeetingLink.find(in: ["https://hec.zoom.us/j/123456789?pwd=x"])?.host == "hec.zoom.us")
        #expect(MeetingLink.find(in: ["<https://teams.microsoft.com/l/meetup-join/19%3ameeting>"])?.host == "teams.microsoft.com")
        #expect(MeetingLink.find(in: ["https://example.com/zoom.us", "Amphi Blériot"]) == nil)
        #expect(MeetingLink.find(in: ["https://evilzoom.us/j/1"]) == nil)
    }
}
