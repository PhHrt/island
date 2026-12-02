import Foundation

/// Île large : une page « Général » en colonnes, et des pages qui n'existent que quand il y a quelque chose
/// (une question de Claude, des fichiers, des sessions). On passe de l'une à l'autre par des points ou à deux doigts.
public enum IslandPage: Hashable, Sendable {
    /// Page Général ; s'il y a trop de colonnes pour la largeur, elle continue sur une deuxième page (index 1…).
    case general(Int)
    /// Un agent attend une réponse : autorisation, question ou plan (ou alerte de Gemini).
    case claude
    /// Étagère et dernier envoi Portal.
    case files
    /// Sessions d'agents en cours.
    case agents

    public var label: String {
        switch self {
        case .general(let i): i == 0 ? String(localized: "Général") : String(localized: "Général \(i + 1)")
        case .claude: String(localized: "Décision")
        case .files: String(localized: "Fichiers")
        case .agents: String(localized: "Sessions")
        }
    }
}

/// Colonnes de la page Général. Plusieurs blocs de l'ancienne île partagent une colonne (la réunion et le vol
/// forment « Aujourd'hui », le quota et les mesures du Mac forment « Mac »).
public enum GeneralColumn: String, Hashable, Sendable, Identifiable, Codable, CaseIterable {
    case music, today, reminders, shortcuts, mac, sessions

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .music: String(localized: "En lecture")
        case .today: String(localized: "Aujourd'hui")
        case .reminders: String(localized: "Rappels")
        case .shortcuts: String(localized: "Raccourcis")
        case .mac: "Mac"
        case .sessions: String(localized: "Agents")
        }
    }

    /// Largeur souhaitée (points) : la musique prend plus de place, les autres colonnes la même.
    public var width: Double {
        switch self {
        case .music: 260
        case .sessions: 220
        default: 150
        }
    }
}

public enum IslandPages {
    /// Sessions Claude Code affichées en colonne dans le Général ; au-delà, elles ont leur page.
    public static let sessionsInColumn = 3

    /// Espace entre deux colonnes.
    public static let columnSpacing: Double = 20

    /// Colonne où va un bloc ; nil pour ceux qui ont leur propre page (étagère, Portal).
    public static func column(for section: ExpandedSection) -> GeneralColumn? {
        switch section {
        case .music: .music
        case .agenda, .flight: .today
        case .reminders: .reminders
        case .shortcuts: .shortcuts
        case .claudeUsage, .systemStats: .mac
        case .agents: .sessions
        case .shelf, .portal: nil
        }
    }

    /// Colonnes dans l'ordre choisi dans les réglages (une colonne prend la place de son premier bloc visible).
    public static func columns(order: [ExpandedSection], isVisible: (ExpandedSection) -> Bool) -> [GeneralColumn] {
        var result: [GeneralColumn] = []
        for section in order where isVisible(section) {
            if let c = column(for: section), !result.contains(c) { result.append(c) }
        }
        return result
    }

    /// Répartit les colonnes en pages qui tiennent dans la largeur disponible (au moins une colonne par page).
    public static func chunk(_ columns: [GeneralColumn], available: Double) -> [[GeneralColumn]] {
        var pages: [[GeneralColumn]] = []
        var current: [GeneralColumn] = []
        var used: Double = 0
        for c in columns {
            let needed = current.isEmpty ? c.width : used + columnSpacing + c.width
            if !current.isEmpty, needed > available {
                pages.append(current)
                current = [c]
                used = c.width
            } else {
                current.append(c)
                used = needed
            }
        }
        if !current.isEmpty { pages.append(current) }
        return pages
    }

    /// Pages dans l'ordre des points : Général (et sa suite), puis Claude, Fichiers, Sessions quand elles existent.
    public static func pages(generalCount: Int, claudeWaiting: Bool, hasFiles: Bool, hasAgents: Bool) -> [IslandPage] {
        var result = (0..<max(generalCount, 1)).map { IslandPage.general($0) }
        if claudeWaiting { result.append(.claude) }
        if hasFiles { result.append(.files) }
        if hasAgents { result.append(.agents) }
        return result
    }

    /// Page voisine (`step` = +1 pour la suivante) ; reste sur place au bout.
    public static func neighbor(of page: IslandPage, step: Int, in pages: [IslandPage]) -> IslandPage {
        guard let i = pages.firstIndex(of: page) else { return pages.first ?? .general(0) }
        return pages[max(0, min(pages.count - 1, i + step))]
    }

    /// Page à montrer : celle choisie si elle existe encore, sinon la première.
    public static func resolve(_ page: IslandPage, in pages: [IslandPage]) -> IslandPage {
        pages.contains(page) ? page : (pages.first ?? .general(0))
    }

    /// Largeur de l'île ouverte selon l'écran : un peu plus de la moitié, entre 780 et 1 040 points.
    public static func width(forScreenWidth w: Double) -> Double {
        min(1040, max(780, (w * 0.55).rounded()))
    }
}
