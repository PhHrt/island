import Foundation

/// Les agents de code que Phare sait suivre. Chacun a ses hooks, dans son propre fichier de réglages.
public enum AgentKind: String, CaseIterable, Equatable, Sendable, Identifiable {
    case claude, codex, gemini

    public var id: String { rawValue }

    /// Nom court, affiché à côté de chaque session.
    public var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .gemini: "Gemini"
        }
    }

    /// Nom complet de l'outil, dans les réglages.
    public var productName: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .gemini: "Gemini CLI"
        }
    }

    /// Fichier où l'agent lit ses hooks, relatif au dossier personnel.
    public var settingsPath: String {
        switch self {
        case .claude: ".claude/settings.json"
        case .codex: ".codex/hooks.json"
        case .gemini: ".gemini/settings.json"
        }
    }

    /// Dossier qui signale que l'agent est installé (créé à sa première utilisation).
    public var homeFolder: String {
        switch self {
        case .claude: ".claude"
        case .codex: ".codex"
        case .gemini: ".gemini"
        }
    }

    /// Peut-on répondre à ses demandes d'autorisation depuis l'île ? (Gemini ne fait que prévenir.)
    public var answersFromIsland: Bool { self != .gemini }

    /// Valeur écrite par les scripts ; absente ou inconnue = Claude (anciennes sessions).
    public init(stored: String?) {
        self = stored.flatMap(AgentKind.init(rawValue:)) ?? .claude
    }
}
