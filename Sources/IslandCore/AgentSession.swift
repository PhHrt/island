import Foundation

/// Une session d'agent (Claude Code, Codex, Gemini CLI) suivie par l'île (un fichier écrit par scripts/agent-activity.pl).
public struct AgentSession: Equatable, Sendable, Identifiable {
    public let id: String
    public let agent: AgentKind
    public let activity: AgentActivity
    public let jump: AgentJump

    public init(id: String, agent: AgentKind = .claude, activity: AgentActivity, jump: AgentJump) {
        self.id = id
        self.agent = agent
        self.activity = activity
        self.jump = jump
    }

    /// Dossier des sessions, un fichier JSON par session.
    public static var directoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Phare/agent/sessions")
    }

    /// Nombre maximal de sessions affichées dans l'île.
    public static let maxShown = 4
    /// Une décision attendue reste affichée plus longtemps qu'une simple activité.
    public static let waitingStaleAfter: TimeInterval = 60 * 60
    /// Au-delà, le fichier d'une session est supprimé (session fermée sans SessionEnd).
    public static let deleteAfter: TimeInterval = 24 * 3600

    public static func parse(_ data: Data) -> AgentSession? {
        guard let activity = AgentActivity.parse(data),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let id = json["session"] as? String ?? ""
        guard !id.isEmpty else { return nil }
        let jump = AgentJump(hostSession: json["host"] as? String ?? "",
                             appBundleID: json["app"] as? String ?? "",
                             termProgram: json["term"] as? String ?? "",
                             tty: json["tty"] as? String ?? "")
        return AgentSession(id: id, agent: AgentKind(stored: json["agent"] as? String), activity: activity, jump: jump)
    }

    /// Sessions à afficher : récentes (ou en attente d'une décision), décisions d'abord, puis travail en cours,
    /// puis tâches terminées ; les plus récentes d'abord dans chaque groupe.
    public static func visible(_ sessions: [AgentSession], now: Date) -> [AgentSession] {
        func rank(_ p: AgentActivity.Phase) -> Int {
            switch p { case .waiting: 0; case .working: 1; case .finished: 2 }
        }
        return sessions.filter { s in
            let age = now.timeIntervalSince(s.activity.receivedAt)
            return age < (s.activity.phase == .waiting ? waitingStaleAfter : AgentActivity.staleAfter)
        }
        .sorted { a, b in
            let ra = rank(a.activity.phase), rb = rank(b.activity.phase)
            return ra != rb ? ra < rb : a.activity.receivedAt > b.activity.receivedAt
        }
        .prefix(maxShown).map { $0 }
    }
}

/// De quoi revenir à une session : la session de l'app Claude, ou l'app hôte et le terminal.
public struct AgentJump: Equatable, Sendable {
    public let hostSession: String
    public let appBundleID: String
    public let termProgram: String
    public let tty: String

    public init(hostSession: String, appBundleID: String, termProgram: String, tty: String) {
        self.hostSession = hostSession
        self.appBundleID = appBundleID
        self.termProgram = termProgram
        self.tty = tty
    }

    public enum Action: Equatable, Sendable {
        /// Lien profond de l'app Claude vers la session.
        case openURL(URL)
        /// Onglet de Terminal ou d'iTerm2 qui porte ce tty.
        case terminalTab(app: TerminalApp, tty: String)
        /// Faute de mieux, met l'app hôte au premier plan (VS Code, Ghostty, Warp…).
        case activate(bundleID: String)
        case none
    }

    public enum TerminalApp: String, Sendable { case terminal = "Terminal", iTerm = "iTerm2" }

    public var action: Action {
        if hostSession.range(of: #"^local_[A-Za-z0-9-]+$"#, options: .regularExpression) != nil,
           let url = URL(string: "claude://claude.ai/epitaxy/\(hostSession)") {
            return .openURL(url)
        }
        let validTTY = tty.range(of: #"^/dev/ttys[0-9]+$"#, options: .regularExpression) != nil
        if validTTY, appBundleID == "com.apple.Terminal" || termProgram == "Apple_Terminal" {
            return .terminalTab(app: .terminal, tty: tty)
        }
        if validTTY, appBundleID == "com.googlecode.iterm2" || termProgram == "iTerm.app" {
            return .terminalTab(app: .iTerm, tty: tty)
        }
        if !appBundleID.isEmpty { return .activate(bundleID: appBundleID) }
        return .none
    }

    /// Nom lisible de l'endroit où tourne la session.
    public var placeLabel: String {
        switch action {
        case .openURL: return "app Claude"
        case .terminalTab(let app, _): return app.rawValue
        case .activate(let id):
            switch id {
            case "com.microsoft.VSCode": return "VS Code"
            case "com.mitchellh.ghostty": return "Ghostty"
            case "dev.warp.Warp-Stable": return "Warp"
            case "com.todesktop.230313mzl4w4u92": return "Cursor"
            case "com.anthropic.claudefordesktop": return "app Claude"
            default: return id.split(separator: ".").last.map(String.init) ?? id
            }
        case .none: return ""
        }
    }

    /// Script AppleScript qui sélectionne l'onglet du tty et met sa fenêtre devant.
    public static func appleScript(app: TerminalApp, tty: String) -> String? {
        guard tty.range(of: #"^/dev/ttys[0-9]+$"#, options: .regularExpression) != nil else { return nil }
        switch app {
        case .terminal:
            return """
            tell application "Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "\(tty)" then
                            set selected of t to true
                            set index of w to 1
                            activate
                            return true
                        end if
                    end repeat
                end repeat
                activate
            end tell
            return false
            """
        case .iTerm:
            return """
            tell application "iTerm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is "\(tty)" then
                                select w
                                select t
                                select s
                                activate
                                return true
                            end if
                        end repeat
                    end repeat
                end repeat
                activate
            end tell
            return false
            """
        }
    }
}
