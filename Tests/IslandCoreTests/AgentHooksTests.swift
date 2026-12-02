import Foundation
import Testing
@testable import IslandCore

@Suite("Connecter les agents")
struct AgentHooksTests {
    let script = "/Users/x/Library/Application Support/Phare/hooks/agent-hook.sh"

    /// Réglages d'un utilisateur : un hook à lui, un thème, des plugins.
    var userSettings: [String: Any] {
        ["theme": "dark",
         "enabledPlugins": ["a@b": true],
         "hooks": ["PreToolUse": [["matcher": "Bash", "hooks": [["type": "command", "command": "~/mon-hook.sh"]]]]]]
    }

    func commands(_ s: [String: Any], _ event: String) -> [String] {
        ((s["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? [])
            .flatMap { $0["hooks"] as? [[String: Any]] ?? [] }.compactMap { $0["command"] as? String }
    }

    @Test func connectAddsHooksAndKeepsEverythingElse() {
        let out = AgentHooks.connect(userSettings, script: script)
        #expect(out["theme"] as? String == "dark")
        #expect((out["enabledPlugins"] as? [String: Bool])?["a@b"] == true)
        #expect(commands(out, "PreToolUse").contains("~/mon-hook.sh"))
        #expect(commands(out, "PreToolUse").contains("\"\(script)\" permission"))
        #expect(commands(out, "Stop") == ["\"\(script)\" done", "\"\(script)\" activity"])
        #expect((out["statusLine"] as? [String: Any])?["command"] as? String == "\"\(script)\" statusline")
        #expect(AgentHooks.isConnected(out, script: script))
        #expect(!AgentHooks.isConnected(userSettings, script: script))
    }

    @Test func connectingTwiceDoesNotDuplicate() {
        let twice = AgentHooks.connect(AgentHooks.connect(userSettings, script: script), script: script)
        #expect(commands(twice, "Stop").count == 2)
        #expect(commands(twice, "PreToolUse").count == 3)
    }

    @Test func disconnectRemovesOnlyPhare() {
        let out = AgentHooks.disconnect(AgentHooks.connect(userSettings, script: script))
        #expect(commands(out, "PreToolUse") == ["~/mon-hook.sh"])
        #expect(commands(out, "Stop").isEmpty)
        #expect(out["statusLine"] == nil)
        #expect(out["theme"] as? String == "dark")
    }

    @Test func oldIslandHooksAreReplaced() {
        let old: [String: Any] = ["hooks": ["Stop": [["hooks": [["type": "command",
            "command": "/Users/x/Developer/island/scripts/agent-hook.sh done"]]]]],
            "statusLine": ["type": "command", "command": "/Users/x/Developer/island/scripts/agent-hook.sh statusline"]]
        let out = AgentHooks.connect(old, script: script)
        #expect(commands(out, "Stop") == ["\"\(script)\" done", "\"\(script)\" activity"])
        #expect((out["statusLine"] as? [String: Any])?["command"] as? String == "\"\(script)\" statusline")
    }

    @Test func someoneElsesStatusLineIsKept() {
        var s = userSettings
        s["statusLine"] = ["type": "command", "command": "~/ma-ligne.sh"]
        let out = AgentHooks.connect(s, script: script)
        #expect((out["statusLine"] as? [String: Any])?["command"] as? String == "~/ma-ligne.sh")
        #expect(AgentHooks.statusLineTakenByOther(out))
    }

    @Test func codexGetsTheSameCircuitWithoutStatusLine() {
        let out = AgentHooks.connect([:], script: script, agent: .codex)
        #expect(commands(out, "PermissionRequest") == ["\"\(script)\" permission codex"])
        #expect(commands(out, "Stop") == ["\"\(script)\" done codex", "\"\(script)\" activity codex"])
        #expect(out["statusLine"] == nil)
        #expect(AgentHooks.isConnected(out, script: script, agent: .codex))
        // Les hooks d'un agent ne font pas croire qu'un autre est branché.
        #expect(!AgentHooks.isConnected(out, script: script, agent: .claude))
        #expect(AgentHooks.disconnect(out)["hooks"] == nil)
    }

    @Test func geminiUsesItsEventNamesAndMilliseconds() throws {
        let mine: [String: Any] = ["general": ["vimMode": true],
                                   "hooks": ["BeforeTool": [["matcher": "write_file", "hooks": [["type": "command", "command": "~/garde.sh"]]]],
                                             "disabled": ["autre"]]]
        let out = AgentHooks.connect(mine, script: script, agent: .gemini)
        #expect(commands(out, "BeforeTool") == ["~/garde.sh", "\"\(script)\" activity gemini"])
        #expect(commands(out, "AfterAgent") == ["\"\(script)\" done gemini", "\"\(script)\" activity gemini"])
        #expect(commands(out, "Notification") == ["\"\(script)\" notice gemini", "\"\(script)\" activity gemini"])
        #expect(commands(out, "PreToolUse").isEmpty)
        let hook = try #require(((out["hooks"] as? [String: Any])?["AfterTool"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])
        #expect(hook.first?["timeout"] as? Int == 5000)
        #expect(hook.first?["name"] as? String == "phare-activity")
        #expect(((out["hooks"] as? [String: Any])?["disabled"] as? [String]) == ["autre"])
        #expect((out["general"] as? [String: Bool])?["vimMode"] == true)
        let back = AgentHooks.disconnect(out)
        #expect(commands(back, "BeforeTool") == ["~/garde.sh"])
        #expect(commands(back, "AfterAgent").isEmpty)
    }
}
