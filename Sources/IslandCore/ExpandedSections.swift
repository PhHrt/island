import Foundation

/// Blocs de l'île ouverte, que l'on peut réordonner et masquer dans les réglages.
/// La carte d'autorisation reste toujours en haut, la ligne d'état (date, météo, batterie) toujours en bas.
public enum ExpandedSection: String, CaseIterable, Sendable, Identifiable {
    case music, agenda, flight, reminders, shelf, portal, agents, shortcuts, claudeUsage, systemStats

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .music: String(localized: "Musique et paroles")
        case .agenda: String(localized: "Prochaine réunion")
        case .flight: String(localized: "Météo de vol")
        case .reminders: String(localized: "Rappels du jour")
        case .shelf: String(localized: "Étagère")
        case .portal: String(localized: "Dernier envoi Portal")
        case .agents: String(localized: "Sessions Claude Code")
        case .shortcuts: String(localized: "Raccourcis")
        case .claudeUsage: String(localized: "Quota Claude")
        case .systemStats: String(localized: "Processeur, mémoire, réseau")
        }
    }

    public var symbol: String {
        switch self {
        case .music: "music.note"
        case .agenda: "calendar"
        case .flight: "airplane"
        case .reminders: "checklist"
        case .shelf: "tray.full"
        case .portal: "iphone.and.arrow.forward"
        case .agents: "sparkles"
        case .shortcuts: "square.2.layers.3d"
        case .claudeUsage: "gauge.with.dots.needle.50percent"
        case .systemStats: "cpu"
        }
    }

    /// Ordre par défaut, celui d'avant le réglage.
    public static let defaultOrder: [ExpandedSection] = [.music, .agenda, .flight, .reminders, .shelf, .portal, .agents, .claudeUsage, .shortcuts, .systemStats]

    /// Lit l'ordre enregistré (« agenda,music,… »). Ignore les noms inconnus et les doublons,
    /// et ajoute à la fin les blocs absents (par exemple un bloc ajouté dans une version plus récente).
    public static func order(from stored: String) -> [ExpandedSection] {
        var result: [ExpandedSection] = []
        for name in stored.split(separator: ",") {
            if let s = ExpandedSection(rawValue: name.trimmingCharacters(in: .whitespaces)), !result.contains(s) {
                result.append(s)
            }
        }
        for s in defaultOrder where !result.contains(s) { result.append(s) }
        return result
    }

    public static func serialize(_ order: [ExpandedSection]) -> String {
        order.map(\.rawValue).joined(separator: ",")
    }

    /// Déplace un bloc d'un cran vers le haut (-1) ou vers le bas (+1) ; sans effet aux extrémités.
    public static func moving(_ section: ExpandedSection, by offset: Int, in order: [ExpandedSection]) -> [ExpandedSection] {
        guard let i = order.firstIndex(of: section) else { return order }
        let j = i + offset
        guard order.indices.contains(j) else { return order }
        var result = order
        result.swapAt(i, j)
        return result
    }
}
