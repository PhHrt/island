import Foundation

/// Raccourcis Apple affichés dans l'île : leurs noms, dans l'ordre choisi (6 au plus).
public enum IslandShortcuts {
    public static let maxCount = 6

    /// Lit la liste enregistrée (un nom par ligne). Ignore les lignes vides et les doublons, garde 6 noms au plus.
    public static func parse(_ stored: String) -> [String] {
        var result: [String] = []
        for line in stored.components(separatedBy: .newlines) {
            let name = line.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !result.contains(name) else { continue }
            result.append(name)
            if result.count == maxCount { break }
        }
        return result
    }

    public static func serialize(_ names: [String]) -> String {
        names.joined(separator: "\n")
    }

    /// Ajoute un raccourci à la fin, ou le retire s'il y est déjà. Sans effet si la liste est pleine.
    public static func toggling(_ name: String, in names: [String]) -> [String] {
        if names.contains(name) { return names.filter { $0 != name } }
        guard names.count < maxCount else { return names }
        return names + [name]
    }

    /// Déplace un raccourci d'un cran ; sans effet aux extrémités.
    public static func moving(_ name: String, by offset: Int, in names: [String]) -> [String] {
        guard let i = names.firstIndex(of: name), names.indices.contains(i + offset) else { return names }
        var result = names
        result.swapAt(i, i + offset)
        return result
    }

    /// Noms renvoyés par `shortcuts list`, un par ligne.
    public static func parseList(_ output: String) -> [String] {
        output.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Symbole du bouton, deviné d'après le nom (la commande `shortcuts` ne donne pas l'icône).
    public static func symbol(for name: String) -> String {
        let n = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
        let rules: [([String], String)] = [
            (["lampe", "lumiere", "light", "eclairage"], "lightbulb.fill"),
            (["fond d", "fonds d", "fond d’", "fonds d’", "wallpaper"], "photo.on.rectangle"),
            (["image", "photo", "gif", "capture"], "photo"),
            (["sms", "message", "imessage"], "message.fill"),
            (["mail", "courriel"], "envelope.fill"),
            (["shazam", "musique", "music", "playlist", "quiz"], "music.note"),
            (["pause", "cafe", "break"], "cup.and.saucer.fill"),
            (["minuteur", "timer", "heure", "bloquer", "focus", "concentration"], "timer"),
            (["scenario", "scene", "maison", "home"], "house.fill"),
            (["meteo", "weather"], "cloud.sun.fill"),
            (["note", "journal"], "note.text"),
        ]
        for (keys, symbol) in rules where keys.contains(where: n.contains) { return symbol }
        return "bolt.fill"
    }
}

/// État d'un raccourci lancé depuis l'île.
public enum ShortcutRunState: Equatable, Sendable {
    case running
    case succeeded
    case failed(String)
}
