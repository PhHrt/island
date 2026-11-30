import Testing
@testable import IslandCore

@Suite("Humeur du personnage")
struct AgentMoodTests {
    @Test func followsActivityPhase() {
        #expect(AgentMood.from(phase: .working, permissionPending: false) == .focused)
        #expect(AgentMood.from(phase: .waiting, permissionPending: false) == .curious)
        #expect(AgentMood.from(phase: .finished, permissionPending: false) == .happy)
        #expect(AgentMood.from(phase: nil, permissionPending: false) == .idle)
    }

    @Test func pendingPermissionAlwaysMakesItCurious() {
        #expect(AgentMood.from(phase: .working, permissionPending: true) == .curious)
        #expect(AgentMood.from(phase: nil, permissionPending: true) == .curious)
    }
}
