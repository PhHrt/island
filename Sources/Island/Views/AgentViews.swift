import IslandCore
import SwiftUI

/// Demande d'autorisation de Claude Code : Autoriser ou Refuser sans changer de fenêtre.
/// Sans réponse, la demande expire et Claude Code demande dans le terminal.
struct PermissionCard: View {
    let request: PermissionRequest
    let decide: (PermissionDecision) -> Void

    var body: some View {
        HStack(spacing: 12) {
            AgentCharacterView(mood: .curious)
            VStack(alignment: .leading, spacing: 2) {
                Text("Claude Code demande l'autorisation")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(request.summary)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let project = request.project {
                    Text(project).font(.system(size: 10.5)).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Button("Refuser") { decide(.deny) }
                .buttonStyle(.bordered)
            Button("Autoriser") { decide(.allow) }
                .buttonStyle(.borderedProminent)
                .tint(.green)
        }
        .controlSize(.small)
    }
}

/// Ce que fait Claude Code en ce moment (fichier lu, commande lancée, décision attendue…).
struct AgentActivityRow: View {
    let activity: AgentActivity

    var body: some View {
        HStack(spacing: 8) {
            if Prefs.agentCharacter {
                AgentCharacterView(mood: AgentMood.from(phase: activity.phase, permissionPending: false))
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 18)
            }
            Text(activity.text)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if let project = activity.project {
                Text(project)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
    }

    private var symbol: String {
        switch activity.phase {
        case .working: "ellipsis.circle.fill"
        case .waiting: "hand.raised.fill"
        case .finished: "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        switch activity.phase {
        case .working: .cyan
        case .waiting: .orange
        case .finished: .green
        }
    }
}
