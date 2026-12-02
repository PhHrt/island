import Foundation
import Testing
@testable import IslandCore

@Suite("Permissions des agents IA")
struct AgentPermissionTests {
    private func request(_ id: String, at: Double) -> PermissionRequest {
        PermissionRequest(id: id, tool: "Bash", target: "rm -rf build", project: "island",
                          createdAt: Date(timeIntervalSince1970: at))
    }

    @Test func parsesRequestFromScriptJSON() throws {
        let data = Data(#"{"id":"42-1-7","tool":"Write","target":"/Users/x/dev/island/a.md","cwd":"/Users/x/dev/island","at":1700000000}"#.utf8)
        let r = try #require(PermissionRequest.parse(data))
        #expect(r.id == "42-1-7")
        #expect(r.summary == "Écrit a.md")
        #expect(r.project == "island")
        #expect(r.createdAt == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test func geminiNoticeAndCodexRequest() throws {
        let notice = try #require(PermissionRequest.parse(try JSONSerialization.data(withJSONObject: [
            "id": "n1", "agent": "gemini", "session": "g1", "notice": true, "tool": "run_shell_command",
            "target": "rm -rf build", "cwd": "/Users/p/site", "at": 1_800_000_000, "timeout": 120,
        ])))
        #expect(notice.isNotice)
        #expect(notice.agent == .gemini)
        #expect(notice.session == "g1")
        #expect(notice.summary == "Lance rm -rf build")
        #expect(notice.timeout == 120)
        // Alerte sans outil reconnu : le message de Gemini.
        let plain = PermissionRequest(id: "n2", agent: .gemini, isNotice: true, tool: "", target: "Autoriser l'outil ?",
                                      project: nil, createdAt: Date())
        #expect(plain.summary == "Autoriser l'outil ?")
        #expect(plain.timeout == PermissionRequest.noticeTimeout)

        let codex = try #require(PermissionRequest.parse(try JSONSerialization.data(withJSONObject: [
            "id": "c1", "agent": "codex", "tool": "Bash", "target": "git push", "at": 1_800_000_000,
        ])))
        #expect(codex.agent == .codex)
        #expect(!codex.isNotice)
        #expect(codex.timeout == PermissionRequest.timeout)
        #expect(codex.agent.answersFromIsland)
        #expect(!notice.agent.answersFromIsland)
    }

    @Test func rejectsRequestWithoutId() {
        #expect(PermissionRequest.parse(Data(#"{"tool":"Bash"}"#.utf8)) == nil)
        #expect(PermissionRequest.parse(Data("pas du json".utf8)) == nil)
    }

    @Test func expiresAfterTimeout() {
        let r = request("a", at: 1_000)
        #expect(r.isPending(at: Date(timeIntervalSince1970: 1_000 + PermissionRequest.timeout - 1)))
        #expect(!r.isPending(at: Date(timeIntervalSince1970: 1_000 + PermissionRequest.timeout)))
    }

    @Test func picksOldestPendingUnanswered() {
        let now = Date(timeIntervalSince1970: 1_010)
        let requests = [request("new", at: 1_008), request("old", at: 1_005), request("expired", at: 900)]
        #expect(PermissionRequest.pendingRequest(among: requests, answered: [], now: now)?.id == "old")
        #expect(PermissionRequest.pendingRequest(among: requests, answered: ["old"], now: now)?.id == "new")
        #expect(PermissionRequest.pendingRequest(among: requests, answered: ["old", "new"], now: now) == nil)
    }

    @Test func responseIsValidJSON() throws {
        let data = PermissionRequest.responseData(id: "42-1-7", decision: .allow)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: String])
        #expect(json == ["id": "42-1-7", "decision": "allow"])
    }

    @Test func parsesQuestionsWithTheirOwnTimeout() throws {
        let data = Data(#"""
        {"id":"q1","tool":"AskUserQuestion","cwd":"/Users/x/dev/island","at":1000,"timeout":60,
         "questions":[{"question":"Quel format ?","header":"Format","multiSelect":false,
                       "options":[{"label":"Résumé","description":"Court"},{"label":"Détaillé"},{"description":"sans libellé"}]}]}
        """#.utf8)
        let r = try #require(PermissionRequest.parse(data))
        #expect(r.isQuestion)
        #expect(r.timeout == 60)
        #expect(r.questions.first?.options.map(\.label) == ["Résumé", "Détaillé"])
        #expect(r.questions.first?.options.first?.description == "Court")
        #expect(r.isPending(at: Date(timeIntervalSince1970: 1_050)))
        #expect(!r.isPending(at: Date(timeIntervalSince1970: 1_060)))
        #expect(r.remaining(at: Date(timeIntervalSince1970: 1_049.5)) == 11)
    }

    @Test func parsesAPlanWithItsLongTimeout() throws {
        let data = Data(##"{"id":"p1","tool":"ExitPlanMode","at":1000,"timeout":120,"plan":"# Plan\n1. Faire"}"##.utf8)
        let r = try #require(PermissionRequest.parse(data))
        #expect(r.isPlan)
        #expect(!r.isQuestion)
        #expect(r.plan == "# Plan\n1. Faire")
        #expect(r.timeout == PermissionRequest.planTimeout)
        let approve = try #require(try JSONSerialization.jsonObject(with: PermissionRequest.planApprovalData(id: "p1")) as? [String: String])
        #expect(approve == ["id": "p1", "decision": "approve"])
        let revise = try #require(try JSONSerialization.jsonObject(with: PermissionRequest.planRevisionData(id: "p1", feedback: "Ajoute des tests")) as? [String: String])
        #expect(revise["decision"] == "revise")
        #expect(revise["feedback"] == "Ajoute des tests")
    }

    @Test func permissionKeepsShortTimeout() throws {
        let r = try #require(PermissionRequest.parse(Data(#"{"id":"p","tool":"Bash","at":1000}"#.utf8)))
        #expect(!r.isQuestion)
        #expect(r.timeout == PermissionRequest.timeout)
    }

    @Test func multiSelectJoinsLabelsInOptionOrder() {
        let q = AgentQuestion(question: "Quelles parties ?", options: [.init(label: "Intro"), .init(label: "Plan"), .init(label: "Conclusion")],
                              multiSelect: true)
        #expect(q.answer(selecting: ["Conclusion", "Intro"]) == "Intro, Conclusion")
        #expect(q.answer(selecting: ["Plan"]) == "Plan")
    }

    @Test func answersAndTerminalResponsesAreValidJSON() throws {
        let answers = PermissionRequest.answersData(id: "q1", answers: ["Quel format ?": "Résumé"])
        let json = try #require(try JSONSerialization.jsonObject(with: answers) as? [String: Any])
        #expect(json["decision"] as? String == "answer")
        #expect(json["answers"] as? [String: String] == ["Quel format ?": "Résumé"])
        let terminal = try #require(try JSONSerialization.jsonObject(with: PermissionRequest.terminalData(id: "q1")) as? [String: String])
        #expect(terminal == ["id": "q1", "decision": "terminal"])
    }
}
