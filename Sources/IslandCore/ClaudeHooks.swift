import Foundation

/// Branche Phare sur Claude Code : ajoute (ou retire) ses hooks dans ~/.claude/settings.json, sans toucher au reste.
/// Travaille sur le JSON déjà lu ; la lecture, la sauvegarde et l'écriture du fichier sont faites par l'app.
public enum ClaudeHooks {
    /// Une commande de Phare : son script, où qu'il soit (copie de l'app, ou dépôt d'Island pour les anciennes installations).
    public static func isPhareCommand(_ command: String) -> Bool {
        command.contains("/Phare/hooks/agent-hook.sh") || command.contains("/scripts/agent-hook.sh")
    }

    /// Commande de hook : chemin entre guillemets (« Application Support » contient une espace) puis l'action.
    public static func command(_ script: String, _ action: String) -> String {
        "\"\(script)\" \(action)"
    }

    /// Hooks de Phare, événement par événement : (filtre d'outils, actions et délai éventuel).
    static func entries(script: String) -> [(event: String, matcher: String?, hooks: [[String: Any]])] {
        func hook(_ action: String, timeout: Int? = nil) -> [String: Any] {
            var h: [String: Any] = ["type": "command", "command": command(script, action)]
            if let timeout { h["timeout"] = timeout }
            return h
        }
        return [
            ("UserPromptSubmit", nil, [hook("activity")]),
            ("PreToolUse", nil, [hook("activity")]),
            // Questions à choix et plan : l'île attend la réponse (jusqu'à 2 minutes pour un plan).
            ("PreToolUse", "AskUserQuestion|ExitPlanMode", [hook("permission", timeout: 130)]),
            ("PermissionRequest", "Bash|Write|Edit|MultiEdit|NotebookEdit|WebFetch", [hook("permission", timeout: 25)]),
            ("PostToolUse", nil, [hook("activity")]),
            ("Stop", nil, [hook("done"), hook("activity")]),
            ("Notification", nil, [hook("attention"), hook("activity")]),
            ("SessionEnd", nil, [hook("activity")]),
        ]
    }

    /// Retire tous les hooks de Phare (et sa ligne d'état), en laissant le reste intact.
    public static func disconnect(_ settings: [String: Any]) -> [String: Any] {
        var out = settings
        if var hooks = out["hooks"] as? [String: Any] {
            for (event, value) in hooks {
                guard let groups = value as? [[String: Any]] else { continue }
                let kept: [[String: Any]] = groups.compactMap { group in
                    guard let list = group["hooks"] as? [[String: Any]] else { return group }
                    let remaining = list.filter { !isPhareCommand($0["command"] as? String ?? "") }
                    guard !remaining.isEmpty else { return nil }
                    var g = group
                    g["hooks"] = remaining
                    return g
                }
                hooks[event] = kept.isEmpty ? nil : kept
            }
            out["hooks"] = hooks.isEmpty ? nil : hooks
        }
        if let line = out["statusLine"] as? [String: Any], isPhareCommand(line["command"] as? String ?? "") {
            out["statusLine"] = nil
        }
        return out
    }

    /// Ajoute les hooks de Phare (en remplaçant ceux d'une installation précédente). La ligne d'état n'est prise
    /// que si elle est libre ou déjà à Phare : celle de l'utilisateur n'est jamais écrasée.
    public static func connect(_ settings: [String: Any], script: String) -> [String: Any] {
        var out = disconnect(settings)
        var hooks = out["hooks"] as? [String: Any] ?? [:]
        for entry in entries(script: script) {
            var groups = hooks[entry.event] as? [[String: Any]] ?? []
            var group: [String: Any] = ["hooks": entry.hooks]
            if let matcher = entry.matcher { group["matcher"] = matcher }
            groups.append(group)
            hooks[entry.event] = groups
        }
        out["hooks"] = hooks
        if out["statusLine"] == nil {
            out["statusLine"] = ["type": "command", "command": command(script, "statusline")]
        }
        return out
    }

    /// Branché sur ce script-là ?
    public static func isConnected(_ settings: [String: Any], script: String) -> Bool {
        guard let hooks = settings["hooks"] as? [String: Any] else { return false }
        let needle = command(script, "permission")
        return hooks.values.contains { value in
            (value as? [[String: Any]] ?? []).contains { group in
                (group["hooks"] as? [[String: Any]] ?? []).contains { ($0["command"] as? String) == needle }
            }
        }
    }

    /// La ligne d'état est-elle prise par autre chose que Phare ? (le quota Claude ne pourra alors pas s'afficher)
    public static func statusLineTakenByOther(_ settings: [String: Any]) -> Bool {
        guard let line = settings["statusLine"] as? [String: Any] else { return false }
        return !isPhareCommand(line["command"] as? String ?? "")
    }
}
