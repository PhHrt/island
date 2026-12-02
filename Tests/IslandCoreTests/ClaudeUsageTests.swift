import Foundation
import Testing
@testable import IslandCore

@Suite("Quota Claude")
struct ClaudeUsageTests {
    @Test func parsesStatusLineRateLimits() throws {
        let data = Data(#"{"at":1700000000,"rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1700003600},"seven_day":{"used_percentage":41.2,"resets_at":1700500000}}}"#.utf8)
        let u = try #require(ClaudeUsage.parse(data))
        #expect(u.fiveHour?.percent == 23.5)
        #expect(u.fiveHour?.resetsAt == Date(timeIntervalSince1970: 1_700_003_600))
        #expect(u.sevenDay?.percent == 41.2)
        #expect(u.updatedAt == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test func toleratesMissingWindowsAndRejectsEmpty() {
        let one = ClaudeUsage.parse(Data(#"{"rate_limits":{"seven_day":{"used_percentage":5,"resets_at":10}}}"#.utf8))
        #expect(one?.fiveHour == nil)
        #expect(one?.sevenDay?.percent == 5)
        #expect(ClaudeUsage.parse(Data(#"{"rate_limits":{}}"#.utf8)) == nil)
        #expect(ClaudeUsage.parse(Data("{}".utf8)) == nil)
    }

    @Test func dropsWindowsThatHaveReset() {
        let now = Date(timeIntervalSince1970: 1_000)
        let u = ClaudeUsage(fiveHour: .init(percent: 90, resetsAt: Date(timeIntervalSince1970: 900)),
                            sevenDay: .init(percent: 30, resetsAt: Date(timeIntervalSince1970: 5_000)), updatedAt: now)
        #expect(u.current(at: now)?.fiveHour == nil)
        #expect(u.current(at: now)?.sevenDay?.percent == 30)
        #expect(u.current(at: Date(timeIntervalSince1970: 6_000)) == nil)
    }

    @Test func alertsOncePerThreshold() {
        let reset = Date(timeIntervalSince1970: 10_000)
        let w = { (p: Double) in ClaudeUsage.Window(percent: p, resetsAt: reset) }
        #expect(ClaudeUsage.crossedThreshold(from: w(70), to: w(82)) == 80)
        #expect(ClaudeUsage.crossedThreshold(from: w(82), to: w(85)) == nil)
        #expect(ClaudeUsage.crossedThreshold(from: w(70), to: w(96)) == 95)
        #expect(ClaudeUsage.crossedThreshold(from: nil, to: w(81)) == 80)
        // Fenêtre remise à zéro puis déjà à 85 % : on prévient à nouveau.
        #expect(ClaudeUsage.crossedThreshold(from: ClaudeUsage.Window(percent: 90, resetsAt: Date(timeIntervalSince1970: 1)), to: w(85)) == 80)
    }

    @Test func resetLabels() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Paris")!
        let now = Date(timeIntervalSince1970: 1_700_000_000) // mardi 14 nov. 2023, 23:13 à Paris
        #expect(ClaudeUsage.resetLabel(now.addingTimeInterval(25 * 60), now: now, calendar: cal) == "dans 25 min")
        #expect(ClaudeUsage.resetLabel(now.addingTimeInterval(2 * 3600 + 10 * 60), now: now, calendar: cal) == "dans 2 h 10")
        #expect(ClaudeUsage.resetLabel(now.addingTimeInterval(3 * 3600), now: now, calendar: cal) == "dans 3 h")
        #expect(ClaudeUsage.resetLabel(now.addingTimeInterval(2 * 24 * 3600), now: now, calendar: cal, locale: Locale(identifier: "fr_FR")) == "jeu. 23:13")
    }
}
