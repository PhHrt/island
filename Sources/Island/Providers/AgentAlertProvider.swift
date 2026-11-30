import AppKit
import IslandCore

/// Toast et son à la fin d'une tâche ou à une décision attendue (signaux `done` et `attention`).
@MainActor
final class AgentAlertProvider {
    private weak var model: IslandModel?

    init(model: IslandModel) {
        self.model = model
    }

    func handle(_ signal: AgentSignal) {
        guard case .event(let event) = signal, Prefs.agentAlerts, let model else { return }
        if Prefs.agentSounds {
            NSSound(named: event == .done ? "Glass" : "Ping")?.play()
        }
        model.post(Toast(kind: .agent(event)))
    }
}
