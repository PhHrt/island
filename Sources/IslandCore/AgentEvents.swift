import Foundation

/// Signaux envoyés par les hooks d'un agent IA (Claude Code, voir scripts/agent-hook.sh) à l'île.
/// Le nom de la notification Darwin porte tout le message : aucune donnée n'est transmise.
public enum AgentEvent: String, Equatable, Sendable, CaseIterable {
    /// L'agent a fini sa réponse (hook `Stop`).
    case done
    /// L'agent attend une décision de l'utilisateur (hook `Notification`).
    case attention

    public static let notificationPrefix = "dev.island.agent."

    public init?(notificationName: String) {
        guard notificationName.hasPrefix(Self.notificationPrefix) else { return nil }
        self.init(rawValue: String(notificationName.dropFirst(Self.notificationPrefix.count)))
    }

    public var notificationName: String { Self.notificationPrefix + rawValue }
}
