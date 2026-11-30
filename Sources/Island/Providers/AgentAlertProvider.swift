import AppKit
import IslandCore

/// Reçoit les signaux des hooks Claude Code (scripts/agent-hook.sh) : fin de tâche et décision attendue
/// (toast + son), mise à jour de l'activité (fichier lu par l'île, voir scripts/agent-activity.pl).
/// Canal : notifications Darwin (`notifyutil -p`), sans charge utile. N'importe quel programme local peut les
/// envoyer : le pire cas est un toast ou une activité trompeuse, rien de plus.
@MainActor
final class AgentAlertProvider {
    private weak var model: IslandModel?
    private static weak var current: AgentAlertProvider?

    func start(model: IslandModel) {
        self.model = model
        Self.current = self
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in AgentSignal.allNotificationNames {
            CFNotificationCenterAddObserver(center, observer, agentAlertCallback,
                                            name as CFString, nil, .deliverImmediately)
        }
        refreshActivity()
    }

    func stop() {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                                Unmanaged.passUnretained(self).toOpaque())
        Self.current = nil
    }

    nonisolated fileprivate static func handle(_ rawName: String) {
        guard let signal = AgentSignal(notificationName: rawName) else { return }
        MainActor.assumeIsolated { current?.receive(signal) }
    }

    private func receive(_ signal: AgentSignal) {
        switch signal {
        case .activity:
            refreshActivity()
        case .event(let event):
            guard Prefs.agentAlerts, let model else { return }
            if Prefs.agentSounds {
                NSSound(named: event == .done ? "Glass" : "Ping")?.play()
            }
            model.post(Toast(kind: .agent(event)))
        }
    }

    private func refreshActivity() {
        guard let model else { return }
        guard Prefs.agentActivity, let data = try? Data(contentsOf: AgentActivity.storeURL) else {
            model.agentActivity = nil
            return
        }
        model.agentActivity = AgentActivity.parse(data)
    }
}

/// Callback C : ne peut rien capturer, il renvoie donc le nom sur le main thread.
private let agentAlertCallback: CFNotificationCallback = { _, _, name, _, _ in
    guard let raw = name?.rawValue as String? else { return }
    DispatchQueue.main.async { AgentAlertProvider.handle(raw) }
}
