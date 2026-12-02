import Testing
@testable import IslandCore

@Suite("Signaux des agents IA")
struct AgentEventsTests {
    @Test func parsesKnownNotificationNames() {
        #expect(AgentEvent(notificationName: "io.github.phhrt.phare.agent.done") == .done)
        #expect(AgentEvent(notificationName: "io.github.phhrt.phare.agent.attention") == .attention)
    }

    @Test func ignoresUnknownOrForeignNames() {
        #expect(AgentEvent(notificationName: "io.github.phhrt.phare.agent.other") == nil)
        #expect(AgentEvent(notificationName: "io.github.phhrt.phare.agent.") == nil)
        #expect(AgentEvent(notificationName: "io.github.phhrt.phare.debug") == nil)
        #expect(AgentEvent(notificationName: "com.apple.something.done") == nil)
    }

    @Test func notificationNameRoundTrips() {
        for event in AgentEvent.allCases {
            #expect(AgentEvent(notificationName: event.notificationName) == event)
        }
    }

    @Test func signalsIncludeActivity() {
        #expect(AgentSignal(notificationName: "io.github.phhrt.phare.agent.activity") == .activity)
        #expect(AgentSignal(notificationName: "io.github.phhrt.phare.agent.done") == .event(.done))
        #expect(AgentSignal(notificationName: "io.github.phhrt.phare.agent.nope") == nil)
        #expect(AgentSignal(notificationName: "io.github.phhrt.phare.agent.permission") == .permission)
        #expect(AgentSignal(notificationName: "io.github.phhrt.phare.agent.usage") == .usage)
        #expect(AgentSignal.allNotificationNames.count == AgentEvent.allCases.count + 3)
    }
}
