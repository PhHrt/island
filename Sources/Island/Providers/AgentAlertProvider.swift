import AppKit
import IslandCore

/// Reçoit les signaux « tâche terminée » et « décision attendue » des hooks Claude Code (scripts/agent-hook.sh).
/// Canal : notifications Darwin (`notifyutil -p`), sans charge utile. N'importe quel programme local peut les
/// envoyer, donc le pire cas est un toast trompeur, rien de plus.
@MainActor
final class AgentAlertProvider {
    private weak var model: IslandModel?
    private static weak var current: AgentAlertProvider?

    func start(model: IslandModel) {
        self.model = model
        Self.current = self
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for event in AgentEvent.allCases {
            CFNotificationCenterAddObserver(center, observer, agentAlertCallback,
                                            event.notificationName as CFString, nil, .deliverImmediately)
        }
    }

    func stop() {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                                Unmanaged.passUnretained(self).toOpaque())
        Self.current = nil
    }

    nonisolated fileprivate static func handle(_ rawName: String) {
        guard let event = AgentEvent(notificationName: rawName) else { return }
        MainActor.assumeIsolated { current?.receive(event) }
    }

    private func receive(_ event: AgentEvent) {
        guard Prefs.agentAlerts, let model else { return }
        if Prefs.agentSounds {
            NSSound(named: event == .done ? "Glass" : "Ping")?.play()
        }
        model.post(Toast(kind: .agent(event)))
    }
}

/// Callback C : ne peut rien capturer, il renvoie donc le nom sur le main thread.
private let agentAlertCallback: CFNotificationCallback = { _, _, name, _, _ in
    guard let raw = name?.rawValue as String? else { return }
    DispatchQueue.main.async { AgentAlertProvider.handle(raw) }
}
