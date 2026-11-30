import Testing
@testable import IslandCore

@Suite("Signaux des agents IA")
struct AgentEventsTests {
    @Test func parsesKnownNotificationNames() {
        #expect(AgentEvent(notificationName: "dev.island.agent.done") == .done)
        #expect(AgentEvent(notificationName: "dev.island.agent.attention") == .attention)
    }

    @Test func ignoresUnknownOrForeignNames() {
        #expect(AgentEvent(notificationName: "dev.island.agent.other") == nil)
        #expect(AgentEvent(notificationName: "dev.island.agent.") == nil)
        #expect(AgentEvent(notificationName: "dev.island.debug") == nil)
        #expect(AgentEvent(notificationName: "com.apple.something.done") == nil)
    }

    @Test func notificationNameRoundTrips() {
        for event in AgentEvent.allCases {
            #expect(AgentEvent(notificationName: event.notificationName) == event)
        }
    }

    @Test func signalsIncludeActivity() {
        #expect(AgentSignal(notificationName: "dev.island.agent.activity") == .activity)
        #expect(AgentSignal(notificationName: "dev.island.agent.done") == .event(.done))
        #expect(AgentSignal(notificationName: "dev.island.agent.nope") == nil)
        #expect(AgentSignal(notificationName: "dev.island.agent.permission") == .permission)
        #expect(AgentSignal(notificationName: "dev.island.agent.usage") == .usage)
        #expect(AgentSignal.allNotificationNames.count == AgentEvent.allCases.count + 3)
    }
}
