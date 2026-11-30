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
}
