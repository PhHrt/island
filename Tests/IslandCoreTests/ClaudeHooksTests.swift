import Foundation
import Testing
@testable import IslandCore

@Suite("Connecter Claude Code")
struct ClaudeHooksTests {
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
        let out = ClaudeHooks.connect(userSettings, script: script)
        #expect(out["theme"] as? String == "dark")
        #expect((out["enabledPlugins"] as? [String: Bool])?["a@b"] == true)
        #expect(commands(out, "PreToolUse").contains("~/mon-hook.sh"))
        #expect(commands(out, "PreToolUse").contains("\"\(script)\" permission"))
        #expect(commands(out, "Stop") == ["\"\(script)\" done", "\"\(script)\" activity"])
        #expect((out["statusLine"] as? [String: Any])?["command"] as? String == "\"\(script)\" statusline")
        #expect(ClaudeHooks.isConnected(out, script: script))
        #expect(!ClaudeHooks.isConnected(userSettings, script: script))
    }

    @Test func connectingTwiceDoesNotDuplicate() {
        let twice = ClaudeHooks.connect(ClaudeHooks.connect(userSettings, script: script), script: script)
        #expect(commands(twice, "Stop").count == 2)
        #expect(commands(twice, "PreToolUse").count == 3)
    }

    @Test func disconnectRemovesOnlyPhare() {
        let out = ClaudeHooks.disconnect(ClaudeHooks.connect(userSettings, script: script))
        #expect(commands(out, "PreToolUse") == ["~/mon-hook.sh"])
        #expect(commands(out, "Stop").isEmpty)
        #expect(out["statusLine"] == nil)
        #expect(out["theme"] as? String == "dark")
    }

    @Test func oldIslandHooksAreReplaced() {
        let old: [String: Any] = ["hooks": ["Stop": [["hooks": [["type": "command",
            "command": "/Users/x/Developer/island/scripts/agent-hook.sh done"]]]]],
            "statusLine": ["type": "command", "command": "/Users/x/Developer/island/scripts/agent-hook.sh statusline"]]
        let out = ClaudeHooks.connect(old, script: script)
        #expect(commands(out, "Stop") == ["\"\(script)\" done", "\"\(script)\" activity"])
        #expect((out["statusLine"] as? [String: Any])?["command"] as? String == "\"\(script)\" statusline")
    }

    @Test func someoneElsesStatusLineIsKept() {
        var s = userSettings
        s["statusLine"] = ["type": "command", "command": "~/ma-ligne.sh"]
        let out = ClaudeHooks.connect(s, script: script)
        #expect((out["statusLine"] as? [String: Any])?["command"] as? String == "~/ma-ligne.sh")
        #expect(ClaudeHooks.statusLineTakenByOther(out))
    }
}
