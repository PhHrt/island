import Foundation
import IslandCore

/// Reçoit les notifications Darwin envoyées par les hooks (scripts/agent-hook.sh) et les transmet aux abonnés.
/// Canal sans charge utile : n'importe quel programme local peut les envoyer. Le pire cas est un toast,
/// une activité ou une demande trompeurs, rien de plus.
@MainActor
final class AgentSignalCenter {
    private static weak var current: AgentSignalCenter?
    private var subscribers: [(AgentSignal) -> Void] = []
    private var isRunning = false

    func subscribe(_ handler: @escaping (AgentSignal) -> Void) {
        subscribers.append(handler)
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        Self.current = self
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in AgentSignal.allNotificationNames {
            CFNotificationCenterAddObserver(center, observer, agentSignalCallback,
                                            name as CFString, nil, .deliverImmediately)
        }
    }

    func stop() {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                                Unmanaged.passUnretained(self).toOpaque())
        Self.current = nil
        isRunning = false
    }

    nonisolated fileprivate static func deliver(_ rawName: String) {
        guard let signal = AgentSignal(notificationName: rawName) else { return }
        MainActor.assumeIsolated { current?.dispatch(signal) }
    }

    private func dispatch(_ signal: AgentSignal) {
        for handler in subscribers { handler(signal) }
    }
}

/// Callback C : ne peut rien capturer, il renvoie donc le nom sur le main thread.
private let agentSignalCallback: CFNotificationCallback = { _, _, name, _, _ in
    guard let raw = name?.rawValue as String? else { return }
    DispatchQueue.main.async { AgentSignalCenter.deliver(raw) }
}
