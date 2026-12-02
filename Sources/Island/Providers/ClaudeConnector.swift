import Foundation
import IslandCore

/// « Connecter Claude Code » : recopie les scripts des hooks livrés avec Phare dans Application Support/Phare/hooks
/// (un chemin qui ne bouge pas, même si l'app est déplacée) et les déclare dans ~/.claude/settings.json.
/// Une copie de sauvegarde du fichier est faite avant chaque modification ; les autres réglages ne bougent pas.
@MainActor
enum ClaudeConnector {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static var hooksDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Phare/hooks")
    }

    static var script: String { hooksDir.appendingPathComponent("agent-hook.sh").path }

    static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    /// Réglages actuels ; fichier absent = vide. Un fichier illisible n'est jamais réécrit.
    static func readSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return [:] }
        let data = try Data(contentsOf: settingsURL)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure(message: String(localized: "Le fichier ~/.claude/settings.json n'est pas lisible : rien n'a été modifié."))
        }
        return json
    }

    static var isConnected: Bool {
        (try? readSettings()).map { ClaudeHooks.isConnected($0, script: script) } ?? false
    }

    static var statusLineTakenByOther: Bool {
        (try? readSettings()).map(ClaudeHooks.statusLineTakenByOther) ?? false
    }

    static func connect() throws {
        try installScripts()
        try write(ClaudeHooks.connect(try readSettings(), script: script))
        DebugLog.write("claude: hooks connectés")
    }

    static func disconnect() throws {
        try write(ClaudeHooks.disconnect(try readSettings()))
        DebugLog.write("claude: hooks retirés")
    }

    /// Au lancement, si Phare est connecté : remet les scripts à jour (une nouvelle version de l'app peut les changer).
    static func refreshIfConnected() {
        guard isConnected else { return }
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

    private static func write(_ settings: [String: Any]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: settingsURL.path) {
            let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)
                .timeSeparator(.omitted).dateTimeSeparator(.standard))
            let backup = settingsURL.deletingLastPathComponent().appendingPathComponent("settings.json.phare-sauvegarde-\(stamp)")
            try? fm.copyItem(at: settingsURL, to: backup)
        }
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        try data.write(to: settingsURL, options: .atomic)
    }
}
