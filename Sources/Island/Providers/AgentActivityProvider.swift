import AppKit
import Foundation
import IslandCore

/// Sessions Claude Code (un fichier par session, écrit par scripts/agent-activity.pl), relues à chaque signal
/// `activity` et toutes les 30 s pour retirer les sessions inactives. Un clic sur une session y ramène.
@MainActor
final class AgentActivityProvider {
    private weak var model: IslandModel?
    private var timer: Timer?

    init(model: IslandModel) {
        self.model = model
        model.jumpToSession = { [weak self] session in self?.jump(to: session) }
    }

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer?.tolerance = 5
    }

    func handle(_ signal: AgentSignal) {
        if case .activity = signal { refresh() }
    }

    private func refresh() {
        guard let model else { return }
        guard Prefs.agentActivity else {
            if !model.agentSessions.isEmpty { model.agentSessions = [] }
            return
        }
        let now = Date()
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: AgentSession.directoryURL,
                                                 includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var sessions: [AgentSession] = []
        for url in files where url.pathExtension == "json" {
            // Session fermée sans SessionEnd : on fait le ménage au bout d'un jour.
            if let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               now.timeIntervalSince(modified) > AgentSession.deleteAfter {
                try? fm.removeItem(at: url)
                continue
            }
            if let data = try? Data(contentsOf: url), let s = AgentSession.parse(data) { sessions.append(s) }
        }
        let shown = AgentSession.visible(sessions, now: now)
        if shown != model.agentSessions { model.agentSessions = shown }
    }

    /// Ramène à la session : lien de l'app Claude, onglet de Terminal ou d'iTerm2, ou app hôte.
    private func jump(to session: AgentSession) {
        let action = session.jump.action
        DebugLog.write("agent: retour à la session (\(session.jump.placeLabel))")
        switch action {
        case .openURL(let url):
            NSWorkspace.shared.open(url)
        case .terminalTab(let app, let tty):
            guard let source = AgentJump.appleScript(app: app, tty: tty) else { return }
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let error {
                DebugLog.write("agent: AppleScript en échec \(error[NSAppleScript.errorNumber] ?? "")")
                activate(bundleID: app == .terminal ? "com.apple.Terminal" : "com.googlecode.iterm2")
            }
        case .activate(let bundleID):
            activate(bundleID: bundleID)
        case .none:
            return
        }
        model?.isExpanded = false
    }

    private func activate(bundleID: String) {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            running.activate()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
