import Foundation

/// Island est devenue Phare (nouvel identifiant d'app) : au premier lancement, on reprend les réglages et les
/// données de l'ancienne version pour que rien ne se perde. Une seule fois ; l'ancien domaine reste intact.
enum LegacyMigration {
    static let oldDomain = "dev.island.app"
    private static let doneKey = "migratedFromIsland"

    static func run() {
        let defaults = UserDefaults.standard
        // Déjà utilisateur (Island ou Phare avant l'accueil) : pas d'accueil.
        if defaults.object(forKey: Prefs.Key.onboardingDone) == nil,
           defaults.bool(forKey: doneKey) || defaults.persistentDomain(forName: oldDomain) != nil {
            defaults.set(true, forKey: Prefs.Key.onboardingDone)
        }
        guard !defaults.bool(forKey: doneKey) else { return }
        // Réglages : seulement ceux que Phare n'a pas déjà (avant l'enregistrement des valeurs par défaut).
        let current = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        if let old = defaults.persistentDomain(forName: oldDomain) {
            for (key, value) in old where current[key] == nil { defaults.set(value, forKey: key) }
        }
        // Données : étagère, sessions Claude Code, envois vers l'iPhone.
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let oldDir = support.appendingPathComponent("Island"), newDir = support.appendingPathComponent("Phare")
        merge(oldDir, into: newDir)
        defaults.set(true, forKey: doneKey)
    }

    /// Déplace le contenu de l'ancien dossier dans le nouveau, élément par élément : le nouveau peut déjà
    /// exister (les hooks de Claude Code y écrivent dès qu'ils sont mis à jour). Ce qui existe déjà n'est pas écrasé.
    static func merge(_ old: URL, into new: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: old.path) else { return }
        guard fm.fileExists(atPath: new.path) else { try? fm.moveItem(at: old, to: new); return }
        for name in (try? fm.contentsOfDirectory(atPath: old.path)) ?? [] {
            let from = old.appendingPathComponent(name), to = new.appendingPathComponent(name)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: to.path, isDirectory: &isDir) {
                if isDir.boolValue { merge(from, into: to) }
            } else {
                try? fm.moveItem(at: from, to: to)
            }
        }
        if ((try? fm.contentsOfDirectory(atPath: old.path)) ?? []).isEmpty { try? fm.removeItem(at: old) }
    }
}
