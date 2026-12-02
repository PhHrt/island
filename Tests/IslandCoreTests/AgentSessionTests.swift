import Foundation
import Testing
@testable import IslandCore

@Suite("Sessions d'agents")
struct AgentSessionTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func data(_ fields: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: fields)
    }

    func session(_ id: String, event: String, ago: TimeInterval) -> AgentSession {
        AgentSession.parse(data(["session": id, "event": event, "tool": "Bash", "target": "ls",
                                 "cwd": "/tmp/\(id)", "at": now.timeIntervalSince1970 - ago]))!
    }

    @Test func parsesSessionAndJump() throws {
        let s = try #require(AgentSession.parse(data([
            "session": "abc", "event": "PreToolUse", "tool": "Read", "target": "/x/App.swift",
            "cwd": "/Users/p/island", "at": 1_800_000_000, "host": "local_1234-ab", "app": "com.anthropic.claudefordesktop",
        ])))
        #expect(s.id == "abc")
        #expect(s.activity.text == "Lit App.swift")
        #expect(s.activity.project == "island")
        #expect(s.jump.action == .openURL(URL(string: "claude://claude.ai/epitaxy/local_1234-ab")!))
        #expect(s.jump.placeLabel == "app Claude")
    }

    @Test func otherAgentsAndTheirWords() throws {
        let gemini = try #require(AgentSession.parse(data([
            "session": "g1", "agent": "gemini", "event": "BeforeTool", "tool": "run_shell_command",
            "target": "npm test", "cwd": "/Users/p/site", "at": 1_800_000_000,
        ])))
        #expect(gemini.agent == .gemini)
        #expect(gemini.activity.text == "Lance npm test")
        #expect(gemini.activity.phase == .working)
        let done = try #require(AgentSession.parse(data(["session": "g1", "agent": "gemini", "event": "AfterAgent"])))
        #expect(done.activity.phase == .finished)

        let patch = "*** Begin Patch\n*** Update File: Sources/App/Main.swift\n@@\n-a\n+b"
        let codex = try #require(AgentSession.parse(data([
            "session": "c1", "agent": "codex", "event": "PreToolUse", "tool": "apply_patch", "target": patch,
        ])))
        #expect(codex.agent == .codex)
        #expect(codex.activity.text == "Modifie Main.swift")
        // Sessions d'avant : sans agent, c'est Claude.
        #expect(session("x", event: "Stop", ago: 0).agent == .claude)
        #expect(AgentKind(stored: "inconnu") == .claude)
    }

    @Test func rejectsFileWithoutSession() {
        #expect(AgentSession.parse(data(["event": "Stop", "at": 1_800_000_000])) == nil)
    }

    @Test func ordersWaitingThenWorkingThenFinished() {
        let list = [
            session("fini", event: "Stop", ago: 30),
            session("travail-ancien", event: "PreToolUse", ago: 120),
            session("attente", event: "Notification", ago: 300),
            session("travail-récent", event: "PostToolUse", ago: 10),
        ]
        #expect(AgentSession.visible(list, now: now).map(\.id) == ["attente", "travail-récent", "travail-ancien", "fini"])
    }

    @Test func dropsStaleButKeepsWaitingLonger() {
        let list = [
            session("vieux", event: "PreToolUse", ago: 11 * 60),
            session("attente", event: "Notification", ago: 30 * 60),
            session("attente-oubliée", event: "Notification", ago: 61 * 60),
        ]
        #expect(AgentSession.visible(list, now: now).map(\.id) == ["attente"])
    }

    @Test func showsAtMostFour() {
        let list = (0..<6).map { session("s\($0)", event: "PreToolUse", ago: Double($0)) }
        #expect(AgentSession.visible(list, now: now).map(\.id) == ["s0", "s1", "s2", "s3"])
    }

    @Test func jumpActions() {
        func j(_ host: String = "", _ app: String = "", _ term: String = "", _ tty: String = "") -> AgentJump.Action {
            AgentJump(hostSession: host, appBundleID: app, termProgram: term, tty: tty).action
        }
        #expect(j("", "com.apple.Terminal", "Apple_Terminal", "/dev/ttys003") == .terminalTab(app: .terminal, tty: "/dev/ttys003"))
        #expect(j("", "com.googlecode.iterm2", "iTerm.app", "/dev/ttys012") == .terminalTab(app: .iTerm, tty: "/dev/ttys012"))
        #expect(j("", "com.microsoft.VSCode", "vscode", "/dev/ttys004") == .activate(bundleID: "com.microsoft.VSCode"))
        #expect(j("", "com.apple.Terminal", "Apple_Terminal", "") == .activate(bundleID: "com.apple.Terminal"))
        #expect(j("local_\"; do shell script \"x") == .none)
        #expect(j() == .none)
    }

    @Test func appleScriptRefusesOddTTY() {
        #expect(AgentJump.appleScript(app: .terminal, tty: "/dev/ttys003\" & quit") == nil)
        #expect(AgentJump.appleScript(app: .iTerm, tty: "/dev/ttys007")?.contains("\"/dev/ttys007\"") == true)
    }
}
