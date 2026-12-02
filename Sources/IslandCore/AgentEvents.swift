import Foundation

/// Signaux envoyés par les hooks d'un agent IA (Claude Code, voir scripts/agent-hook.sh) à l'île.
/// Le nom de la notification Darwin porte le type de signal. Les détails (activité) passent par un fichier.
public enum AgentEvent: String, Equatable, Sendable, CaseIterable {
    /// L'agent a fini sa réponse (hook `Stop`).
    case done
    /// L'agent attend une décision de l'utilisateur (hook `Notification`).
    case attention

    public static let notificationPrefix = "io.github.phhrt.phare.agent."

    public init?(notificationName: String) {
        guard notificationName.hasPrefix(Self.notificationPrefix) else { return nil }
        self.init(rawValue: String(notificationName.dropFirst(Self.notificationPrefix.count)))
    }

    public var notificationName: String { Self.notificationPrefix + rawValue }
}

/// Tous les signaux reçus par l'île : une fin ou une décision (toast), ou une mise à jour de l'activité.
public enum AgentSignal: Equatable, Sendable {
    case event(AgentEvent)
    case activity
    case permission
    /// Nouveaux chiffres de quota (ligne d'état de Claude Code).
    case usage

    public static let activityNotificationName = AgentEvent.notificationPrefix + "activity"
    public static let permissionNotificationName = AgentEvent.notificationPrefix + "permission"
    public static let usageNotificationName = AgentEvent.notificationPrefix + "usage"

    public static var allNotificationNames: [String] {
        AgentEvent.allCases.map(\.notificationName) + [activityNotificationName, permissionNotificationName, usageNotificationName]
    }

    public init?(notificationName: String) {
        if notificationName == Self.activityNotificationName {
            self = .activity
        } else if notificationName == Self.permissionNotificationName {
            self = .permission
        } else if notificationName == Self.usageNotificationName {
            self = .usage
        } else if let event = AgentEvent(notificationName: notificationName) {
            self = .event(event)
        } else {
            return nil
        }
    }
}
