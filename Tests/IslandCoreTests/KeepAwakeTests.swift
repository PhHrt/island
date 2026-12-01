import Foundation
import Testing
@testable import IslandCore

@Suite("Mac éveillé")
struct KeepAwakeTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func session(_ event: String, ago: TimeInterval) -> AgentSession {
        let data = try! JSONSerialization.data(withJSONObject: [
            "session": "s", "event": event, "tool": "Bash", "target": "swift build", "at": now.timeIntervalSince1970 - ago,
        ])
        return AgentSession.parse(data)!
    }

    @Test func manualKeepsScreenOnUntilItsEnd() {
        #expect(KeepAwake.level(manualOn: true, manualUntil: nil, autoForAgents: false, sessions: [], now: now) == .display)
        #expect(KeepAwake.level(manualOn: true, manualUntil: now.addingTimeInterval(60), autoForAgents: false,
                                sessions: [], now: now) == .display)
        #expect(KeepAwake.level(manualOn: true, manualUntil: now.addingTimeInterval(-1), autoForAgents: false,
                                sessions: [], now: now) == .off)
        #expect(KeepAwake.level(manualOn: false, manualUntil: nil, autoForAgents: false, sessions: [], now: now) == .off)
    }

    @Test func workingAgentKeepsTheMacAwakeButNotTheScreen() {
        let working = [session("PreToolUse", ago: 5 * 60)]
        #expect(KeepAwake.level(manualOn: false, manualUntil: nil, autoForAgents: true, sessions: working, now: now) == .system)
        #expect(KeepAwake.level(manualOn: false, manualUntil: nil, autoForAgents: false, sessions: working, now: now) == .off)
        // Le manuel l'emporte : écran allumé aussi.
        #expect(KeepAwake.level(manualOn: true, manualUntil: nil, autoForAgents: true, sessions: working, now: now) == .display)
    }

    @Test func finishedOrStaleSessionsLetTheMacSleep() {
        #expect(!KeepAwake.agentWorking([session("Stop", ago: 10)], now: now))
        #expect(!KeepAwake.agentWorking([session("PreToolUse", ago: KeepAwake.agentGrace + 1)], now: now))
        #expect(KeepAwake.agentWorking([session("Stop", ago: 10), session("PostToolUse", ago: 60)], now: now))
    }

    @Test func labels() {
        #expect(KeepAwake.remainingLabel(until: now.addingTimeInterval(12 * 60), now: now) == "12 min")
        #expect(KeepAwake.remainingLabel(until: now.addingTimeInterval(80 * 60), now: now) == "1 h 20")
        #expect(KeepAwake.remainingLabel(until: now.addingTimeInterval(7200), now: now) == "2 h")
        #expect(KeepAwake.durationLabel(nil) == "Jusqu'à ce que je l'arrête")
        #expect(KeepAwake.durationLabel(3600) == "1 h")
    }
}
