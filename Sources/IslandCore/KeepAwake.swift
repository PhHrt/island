import Foundation

/// Garder le Mac éveillé : à la main (avec ou sans durée), ou tout seul pendant qu'une session Claude Code travaille.
public enum KeepAwake {
    public enum Level: Equatable, Sendable {
        /// macOS gère la veille comme d'habitude.
        case off
        /// Le Mac ne se met pas en veille ; l'écran, lui, peut s'éteindre (tâche d'agent en cours).
        case system
        /// Ni veille ni extinction de l'écran (demandé à la main).
        case display
    }

    /// Après le dernier signal « au travail » d'une session, on la considère encore active pendant ce temps :
    /// une commande longue (compilation, tests) n'envoie rien tant qu'elle tourne.
    public static let agentGrace: TimeInterval = 15 * 60

    /// Durées proposées pour l'éveil à la main (nil : jusqu'à ce qu'on l'arrête).
    public static let durations: [TimeInterval?] = [nil, 3600, 2 * 3600, 4 * 3600]

    public static func level(manualOn: Bool, manualUntil: Date?, autoForAgents: Bool,
                             sessions: [AgentSession], now: Date) -> Level {
        if manualOn, manualUntil.map({ $0 > now }) ?? true { return .display }
        if autoForAgents, agentWorking(sessions, now: now) { return .system }
        return .off
    }

    /// Une session Claude Code travaille (ou vient de travailler) : dernier signal « au travail » récent.
    public static func agentWorking(_ sessions: [AgentSession], now: Date) -> Bool {
        sessions.contains { $0.activity.phase == .working && now.timeIntervalSince($0.activity.receivedAt) < agentGrace }
    }

    /// « 1 h 20 », « 12 min », pour le temps restant d'un éveil à la main.
    public static func remainingLabel(until: Date, now: Date) -> String {
        let minutes = max(1, Int((until.timeIntervalSince(now) / 60).rounded(.up)))
        if minutes < 60 { return "\(minutes) min" }
        let m = minutes % 60
        return m == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(String(format: "%02d", m))"
    }

    public static func durationLabel(_ duration: TimeInterval?) -> String {
        guard let duration else { return String(localized: "Jusqu'à ce que je l'arrête") }
        return "\(Int(duration / 3600)) h"
    }
}
