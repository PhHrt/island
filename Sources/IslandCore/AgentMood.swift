import Foundation

/// Humeur du petit personnage qui accompagne l'activité de l'agent. Pure logique, sans affichage.
public enum AgentMood: Equatable, Sendable {
    /// Rien à signaler.
    case idle
    /// L'agent travaille.
    case focused
    /// L'agent attend une décision, ou une demande de permission est en cours.
    case curious
    /// L'agent a terminé.
    case happy

    public static func from(phase: AgentActivity.Phase?, permissionPending: Bool) -> AgentMood {
        if permissionPending { return .curious }
        switch phase {
        case .working: return .focused
        case .waiting: return .curious
        case .finished: return .happy
        case nil: return .idle
        }
    }
}
