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
    private var answered: Set<String> = []
    private var expiryTask: Task<Void, Never>?

    func start(model: IslandModel) {
        self.model = model
        Self.current = self
        model.respondToPermission = { [weak self] request, decision in self?.respond(request, decision) }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in AgentSignal.allNotificationNames {
            CFNotificationCenterAddObserver(center, observer, agentAlertCallback,
                                            name as CFString, nil, .deliverImmediately)
        }
        refreshActivity()
        refreshPermission()
    }

    func stop() {
        expiryTask?.cancel()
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
        case .permission:
            refreshPermission()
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

    /// Affiche la plus ancienne demande en attente. Une demande sans réponse expire seule (le terminal reprend).
    private func refreshPermission() {
        guard let model else { return }
        guard Prefs.agentPermissions else {
            model.pendingPermission = nil
            return
        }
        model.pendingPermission = PermissionRequest.pendingRequest(
            among: AgentPermissions.loadRequests(), answered: answered, now: Date())
        if model.pendingPermission != nil { scheduleExpiry() }
    }

    private func scheduleExpiry() {
        expiryTask?.cancel()
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(PermissionRequest.timeout + 0.5))
            guard !Task.isCancelled else { return }
            self?.refreshPermission()
        }
    }

    private func respond(_ request: PermissionRequest, _ decision: PermissionDecision) {
        answered.insert(request.id)
        AgentPermissions.respond(to: request, with: decision)
        refreshPermission()
    }
}

/// Callback C : ne peut rien capturer, il renvoie donc le nom sur le main thread.
private let agentAlertCallback: CFNotificationCallback = { _, _, name, _, _ in
    guard let raw = name?.rawValue as String? else { return }
    DispatchQueue.main.async { AgentAlertProvider.handle(raw) }
}
