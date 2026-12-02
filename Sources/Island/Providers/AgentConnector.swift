import Foundation
import IslandCore

/// « Connecter » un agent : recopie les scripts des hooks livrés avec Phare dans Application Support/Phare/hooks
/// (un chemin qui ne bouge pas, même si l'app est déplacée) et les déclare dans le fichier de l'agent
/// (~/.claude/settings.json, ~/.codex/hooks.json, ~/.gemini/settings.json).
/// Une copie de sauvegarde du fichier est faite avant chaque modification ; les autres réglages ne bougent pas.
@MainActor
struct AgentConnector {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    let kind: AgentKind

    init(_ kind: AgentKind) { self.kind = kind }

    static var hooksDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Phare/hooks")
    }

    static var script: String { hooksDir.appendingPathComponent("agent-hook.sh").path }

    var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(kind.settingsPath)
    }

    /// Chemin affiché, par exemple « ~/.codex/hooks.json ».
    var displayPath: String { "~/" + kind.settingsPath }

    /// L'agent a déjà servi sur ce Mac (son dossier existe).
    var isInstalled: Bool {
        FileManager.default.fileExists(atPath: FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(kind.homeFolder).path)
    }

    /// Réglages actuels ; fichier absent = vide. Un fichier illisible n'est jamais réécrit.
    func readSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return [:] }
        let data = try Data(contentsOf: settingsURL)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure(message: String(localized: "Le fichier \(displayPath) n'est pas lisible : rien n'a été modifié."))
        }
        return json
    }

    var isConnected: Bool {
        (try? readSettings()).map { AgentHooks.isConnected($0, script: Self.script, agent: kind) } ?? false
    }

    /// Seulement pour Claude : la ligne d'état qui donne le quota.
    var statusLineTakenByOther: Bool {
        kind == .claude && ((try? readSettings()).map(AgentHooks.statusLineTakenByOther) ?? false)
    }

    func connect() throws {
        try Self.installScripts()
        try write(AgentHooks.connect(try readSettings(), script: Self.script, agent: kind))
        DebugLog.write("\(kind.rawValue): hooks connectés")
    }

    func disconnect() throws {
        try write(AgentHooks.disconnect(try readSettings()))
        DebugLog.write("\(kind.rawValue): hooks retirés")
    }

    /// Au lancement, si un agent est connecté : remet les scripts à jour (une nouvelle version de l'app peut les changer).
    static func refreshIfConnected() {
        guard AgentKind.allCases.contains(where: { AgentConnector($0).isConnected }) else { return }
        try? installScripts()
    }

    private static func installScripts() throws {
        guard let source = Bundle.main.resourceURL?.appendingPathComponent("hooks"),
              FileManager.default.fileExists(atPath: source.path) else {
            throw Failure(message: String(localized: "Scripts des hooks introuvables dans Phare."))
        }
        let fm = FileManager.default
        try fm.createDirectory(at: hooksDir, withIntermediateDirectories: true)
        for name in try fm.contentsOfDirectory(atPath: source.path) {
            let to = hooksDir.appendingPathComponent(name)
            try? fm.removeItem(at: to)
            try fm.copyItem(at: source.appendingPathComponent(name), to: to)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: to.path)
        }
    }

    private func write(_ settings: [String: Any]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: settingsURL.path) {
            let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)
                .timeSeparator(.omitted).dateTimeSeparator(.standard))
            let backup = settingsURL.deletingLastPathComponent()
                .appendingPathComponent("\(settingsURL.lastPathComponent).phare-sauvegarde-\(stamp)")
            try? fm.copyItem(at: settingsURL, to: backup)
        }
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        try data.write(to: settingsURL, options: .atomic)
    }
}
