import Foundation
import IslandCore

/// Quota d'abonnement Claude (5 heures, 7 jours), relayé par la ligne d'état de Claude Code
/// (scripts/agent-statusline.pl). Relu à chaque signal `usage` et chaque minute pour retirer une fenêtre remise à zéro.
@MainActor
final class ClaudeUsageProvider {
    private weak var model: IslandModel?
    private var timer: Timer?
    /// Dernier relevé lu, pour ne prévenir qu'au franchissement d'un seuil.
    private var last: ClaudeUsage?

    init(model: IslandModel) {
        self.model = model
    }

    func start() {
        refresh(alert: false)
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(alert: false) }
        }
        timer?.tolerance = 10
    }

    func handle(_ signal: AgentSignal) {
        if case .usage = signal { refresh(alert: true) }
    }

    private func refresh(alert: Bool) {
        guard let model else { return }
        guard Prefs.claudeUsage else {
            if model.claudeUsage != nil { model.claudeUsage = nil }
            return
        }
        let read = (try? Data(contentsOf: ClaudeUsage.fileURL)).flatMap(ClaudeUsage.parse)
        let current = read?.current(at: Date())
        if alert, Prefs.claudeUsageAlerts,
           let threshold = ClaudeUsage.crossedThreshold(from: last?.fiveHour, to: current?.fiveHour) {
            DebugLog.write("quota Claude: seuil \(Int(threshold)) % franchi")
            model.post(Toast(kind: .claudeUsage(percent: Int(current?.fiveHour?.percent ?? threshold))))
        }
        if let read { last = read }
        if current != model.claudeUsage { model.claudeUsage = current }
    }
}
