import Foundation
import IslandCore

/// Activité de l'agent (fichier écrit par scripts/agent-activity.pl), lue à chaque signal `activity`.
@MainActor
final class AgentActivityProvider {
    private weak var model: IslandModel?

    init(model: IslandModel) {
        self.model = model
    }

    func start() {
        refresh()
    }

    func handle(_ signal: AgentSignal) {
        if case .activity = signal { refresh() }
    }

    private func refresh() {
        guard let model else { return }
        guard Prefs.agentActivity, let data = try? Data(contentsOf: AgentActivity.storeURL) else {
            model.agentActivity = nil
            return
        }
        model.agentActivity = AgentActivity.parse(data)
    }
}
