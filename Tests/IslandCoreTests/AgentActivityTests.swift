import Foundation
import Testing
@testable import IslandCore

@Suite("Activité des agents IA")
struct AgentActivityTests {
    private func data(_ object: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: object)
    }

    private func signal(event: String, tool: String = "", target: String = "", message: String = "") -> Data {
        data(["event": event, "tool": tool, "target": target, "message": message,
              "cwd": "/Users/toi/dev/island", "at": 1_700_000_000])
    }

    @Test func readsFileNameAndProject() throws {
        let a = try #require(AgentActivity.parse(signal(event: "PreToolUse", tool: "Read",
                                                        target: "/Users/toi/dev/island/Sources/App.swift")))
        #expect(a.phase == .working)
        #expect(a.text == "Lit App.swift")
        #expect(a.project == "island")
    }

    @Test func describesCommandsAndSearches() {
        #expect(AgentActivity.describe(tool: "Bash", target: "git status") == "Lance git status")
        #expect(AgentActivity.describe(tool: "Grep", target: "TODO") == "Cherche TODO")
        #expect(AgentActivity.describe(tool: "Write", target: "/a/b/c.md") == "Écrit c.md")
        #expect(AgentActivity.describe(tool: "Edit", target: "/a/b/c.swift") == "Modifie c.swift")
        #expect(AgentActivity.describe(tool: "Mystery", target: "") == "Utilise Mystery")
    }

    @Test func truncatesLongCommandsOnOneLine() {
        let long = "echo one\necho " + String(repeating: "x", count: 200)
        let text = AgentActivity.describe(tool: "Bash", target: long)
        #expect(!text.contains("\n"))
        #expect(text.hasSuffix("…"))
        #expect(text.count <= "Lance ".count + 61)
    }

    @Test func stopMeansFinished() throws {
        let a = try #require(AgentActivity.parse(signal(event: "Stop")))
        #expect(a.phase == .finished)
        #expect(a.text == "Tâche terminée")
    }

    @Test func notificationUsesItsMessage() throws {
        let a = try #require(AgentActivity.parse(signal(event: "Notification", message: "Claude a besoin de ta permission")))
        #expect(a.phase == .waiting)
        #expect(a.text == "Claude a besoin de ta permission")
        let b = try #require(AgentActivity.parse(signal(event: "Notification")))
        #expect(b.text == "Décision attendue")
    }

    @Test func unknownEventsAreIgnored() {
        #expect(AgentActivity.parse(signal(event: "SessionStart")) == nil)
        #expect(AgentActivity.parse(Data("pas du json".utf8)) == nil)
    }

    @Test func readsTimestamp() throws {
        let a = try #require(AgentActivity.parse(signal(event: "Stop")))
        #expect(a.receivedAt == Date(timeIntervalSince1970: 1_700_000_000))
    }
}
