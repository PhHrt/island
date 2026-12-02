import Foundation

/// Ce que fait l'agent en ce moment, d'après le dernier signal de hook (écrit par scripts/agent-activity.pl).
public struct AgentActivity: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case working, waiting, finished }

    public let phase: Phase
    /// Phrase courte, par exemple « Lit AppDelegate.swift » ou « Lance git status ».
    public let text: String
    /// Dernier composant du dossier de travail de l'agent.
    public let project: String?
    public let receivedAt: Date

    /// Au-delà, le signal est considéré comme périmé et n'est plus affiché.
    public static let staleAfter: TimeInterval = 10 * 60

    /// Fichier écrit par scripts/agent-activity.pl.
    public static var storeURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Phare/agent/last-activity.json")
    }

    public static func parse(_ data: Data) -> AgentActivity? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let event = json["event"] as? String ?? ""
        let tool = json["tool"] as? String ?? ""
        let target = json["target"] as? String ?? ""
        let message = json["message"] as? String ?? ""
        let cwd = json["cwd"] as? String ?? ""
        let receivedAt = (json["at"] as? Double).map { Date(timeIntervalSince1970: $0) }
            ?? (json["at"] as? Int).map { Date(timeIntervalSince1970: Double($0)) }
            ?? Date()

        let phase: Phase
        let text: String
        switch event {
        // Noms de Claude Code et Codex, puis ceux de Gemini CLI.
        case "PreToolUse", "PostToolUse", "BeforeTool", "AfterTool":
            phase = .working
            text = describe(tool: tool, target: target)
        case "UserPromptSubmit", "BeforeAgent":
            phase = .working
            text = String(localized: "Nouvelle demande")
        case "Stop", "AfterAgent":
            phase = .finished
            text = String(localized: "Tâche terminée")
        case "Notification":
            phase = .waiting
            text = message.isEmpty ? String(localized: "Décision attendue") : oneLine(message, limit: 60)
        default:
            return nil
        }
        let project = cwd.isEmpty ? nil : URL(fileURLWithPath: cwd).lastPathComponent
        return AgentActivity(phase: phase, text: text, project: project, receivedAt: receivedAt)
    }

    /// Phrase pour un outil de Claude Code, Codex ou Gemini CLI.
    public static func describe(tool: String, target: String) -> String {
        switch tool {
        case "Read", "read_file", "read_many_files": return labeled(String(localized: "Lit"), fileName(target))
        case "Edit", "MultiEdit", "NotebookEdit", "replace", "edit": return labeled(String(localized: "Modifie"), fileName(target))
        // Codex modifie par patch : le fichier est dans l'en-tête (« *** Update File: chemin »).
        case "apply_patch", "ApplyPatch": return labeled(String(localized: "Modifie"), patchedFile(target))
        case "Write", "write_file": return labeled(String(localized: "Écrit"), fileName(target))
        case "Bash", "run_shell_command", "shell", "shell_command", "exec_command", "local_shell":
            return labeled(String(localized: "Lance"), oneLine(target, limit: 60))
        case "Grep", "Glob", "glob", "grep_search", "search_file_content", "list_directory":
            return labeled(String(localized: "Cherche"), oneLine(target, limit: 60))
        case "WebFetch", "WebSearch", "web_fetch", "google_web_search", "web_search":
            return labeled(String(localized: "Consulte"), oneLine(target, limit: 60))
        case "Task": return String(localized: "Sous-agent")
        case "": return String(localized: "Outil")
        default: return labeled(String(localized: "Utilise \(tool)"), "")
        }
    }

    private static func labeled(_ verb: String, _ object: String) -> String {
        object.isEmpty ? verb : "\(verb) \(object)"
    }

    private static func patchedFile(_ patch: String) -> String {
        for line in patch.components(separatedBy: .newlines) {
            for prefix in ["*** Update File: ", "*** Add File: ", "*** Delete File: "] where line.hasPrefix(prefix) {
                return fileName(String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces))
            }
        }
        return ""
    }

    private static func fileName(_ path: String) -> String {
        path.contains("/") ? URL(fileURLWithPath: path).lastPathComponent : path
    }

    private static func oneLine(_ s: String, limit: Int) -> String {
        let flat = s.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return flat.count > limit ? String(flat.prefix(limit)) + "…" : flat
    }
}
