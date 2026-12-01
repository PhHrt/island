import Foundation
import IOKit.pwr_mgt
import IslandCore
import Observation

/// Empêche la veille du Mac (assertion IOKit, comme `caffeinate`) : à la main depuis l'île, ou tout seul pendant
/// qu'une session Claude Code travaille. Rien n'est gardé au redémarrage d'Island.
@MainActor
final class KeepAwakeProvider {
    private weak var model: IslandModel?
    private var assertion: IOPMAssertionID = 0
    private var current: KeepAwake.Level = .off
    private var timer: Timer?

    init(model: IslandModel) {
        self.model = model
        model.setKeepAwake = { [weak self] duration in self?.setManual(duration) }
        model.stopKeepAwake = { [weak self] in self?.stopManual() }
    }

    func start() {
        evaluate()
        observeSessions()
        // Fin d'un éveil minuté, session d'agent devenue inactive : on réévalue chaque demi-minute.
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluate() }
        }
        timer?.tolerance = 5
    }

    func stop() {
        apply(.off)
    }

    private func setManual(_ duration: TimeInterval?) {
        guard let model else { return }
        model.keepAwakeManual = true
        model.keepAwakeUntil = duration.map { Date().addingTimeInterval($0) }
        evaluate()
    }

    private func stopManual() {
        model?.keepAwakeManual = false
        model?.keepAwakeUntil = nil
        evaluate()
    }

    /// Les sessions Claude Code changent (nouveau signal) : on réévalue tout de suite.
    private func observeSessions() {
        guard let model else { return }
        withObservationTracking { _ = model.agentSessions } onChange: { [weak self] in
            DispatchQueue.main.async {
                self?.evaluate()
                self?.observeSessions()
            }
        }
    }

    private func evaluate() {
        guard let model else { return }
        let now = Date()
        if model.keepAwakeManual, let until = model.keepAwakeUntil, until <= now {
            model.keepAwakeManual = false
            model.keepAwakeUntil = nil
        }
        let level = KeepAwake.level(manualOn: model.keepAwakeManual, manualUntil: model.keepAwakeUntil,
                                    autoForAgents: Prefs.keepAwakeForAgents, sessions: model.agentSessions, now: now)
        apply(level)
    }

    private func apply(_ level: KeepAwake.Level) {
        guard level != current else { return }
        if assertion != 0 {
            IOPMAssertionRelease(assertion)
            assertion = 0
        }
        current = level
        model?.keepAwakeLevel = level
        let type: String
        switch level {
        case .off:
            DebugLog.write("éveil: arrêté")
            return
        case .system: type = kIOPMAssertPreventUserIdleSystemSleep as String
        case .display: type = kIOPMAssertPreventUserIdleDisplaySleep as String
        }
        let reason = level == .system ? "Island : une session Claude Code travaille" : "Island : Mac gardé éveillé"
        let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 reason as CFString, &assertion)
        DebugLog.write("éveil: \(level == .system ? "Mac (agent)" : "Mac et écran") \(result == kIOReturnSuccess ? "ok" : "échec \(result)")")
    }
}
