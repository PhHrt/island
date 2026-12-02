import Foundation

/// Disposition de la page Général, réglée par l'utilisateur : des colonnes dans un ordre, chacune avec son contenu,
/// sa largeur et sa page. Une colonne absente de la liste est masquée.
public struct GeneralLayout: Codable, Equatable, Sendable {
    public enum Width: String, Codable, CaseIterable, Sendable {
        case narrow, normal, wide

        public var label: String {
            switch self {
            case .narrow: String(localized: "Étroite")
            case .normal: String(localized: "Normale")
            case .wide: String(localized: "Large")
            }
        }
    }

    /// Ce qu'une colonne peut montrer (selon son genre).
    public enum Content: String, Codable, CaseIterable, Sendable {
        case meeting, flight, cpu, memory, network, quota

        public var label: String {
            switch self {
            case .meeting: String(localized: "Réunion")
            case .flight: String(localized: "Vol")
            case .cpu: String(localized: "Processeur")
            case .memory: String(localized: "Mémoire")
            case .network: String(localized: "Réseau")
            case .quota: String(localized: "Quota Claude")
            }
        }
    }

    public struct Column: Codable, Equatable, Identifiable, Sendable {
        public var kind: GeneralColumn
        public var width: Width
        /// 0 : première page, 1 : deuxième.
        public var page: Int
        public var contents: Set<Content>

        public var id: String { kind.rawValue }

        public init(kind: GeneralColumn, width: Width? = nil, page: Int = 0, contents: Set<Content>? = nil) {
            self.kind = kind
            self.width = width ?? (kind == .music ? .wide : .normal)
            self.page = page
            self.contents = contents ?? Set(GeneralLayout.availableContents(kind))
        }

        /// Largeur en points.
        public var points: Double {
            switch width {
            case .narrow: kind == .music ? 210 : 130
            case .normal: kind == .music ? 250 : 165
            case .wide: kind == .music ? 300 : 230
            }
        }

        public func shows(_ c: Content) -> Bool { contents.contains(c) }
    }

    public var columns: [Column]

    public init(columns: [Column]) {
        self.columns = columns
    }

    /// Ce qu'on peut choisir d'afficher dans une colonne (vide : rien à choisir).
    public static func availableContents(_ kind: GeneralColumn) -> [Content] {
        switch kind {
        case .today: [.meeting, .flight]
        case .mac: [.cpu, .memory, .network, .quota]
        default: []
        }
    }

    /// Disposition par défaut : l'essentiel en page 1, le reste en page 2.
    public static let standard = GeneralLayout(columns: [
        Column(kind: .music), Column(kind: .today), Column(kind: .reminders),
        Column(kind: .sessions, page: 1), Column(kind: .mac, page: 1), Column(kind: .shortcuts, page: 1),
    ])

    /// Reprend l'ancien réglage (ordre des blocs et blocs cochés) : mêmes colonnes, dans le même ordre ;
    /// les quatre premières en page 1.
    public static func migrated(order: [ExpandedSection], isEnabled: (ExpandedSection) -> Bool) -> GeneralLayout {
        let kinds = IslandPages.columns(order: order, isVisible: isEnabled)
        var columns: [Column] = []
        for (i, kind) in kinds.enumerated() {
            var contents = Set(availableContents(kind))
            if kind == .today {
                if !isEnabled(.agenda) { contents.remove(.meeting) }
                if !isEnabled(.flight) { contents.remove(.flight) }
            }
            if kind == .mac {
                if !isEnabled(.systemStats) { contents.subtract([.cpu, .memory, .network]) }
                if !isEnabled(.claudeUsage) { contents.remove(.quota) }
            }
            columns.append(Column(kind: kind, page: i < 4 ? 0 : 1, contents: contents))
        }
        return GeneralLayout(columns: columns)
    }

    /// Colonnes masquées, qu'on peut ajouter.
    public var hidden: [GeneralColumn] {
        GeneralColumn.allCases.filter { kind in !columns.contains { $0.kind == kind } }
    }

    /// Pages dans l'ordre (les pages vides sont sautées), chacune avec ses colonnes dans l'ordre choisi.
    /// Avec `available` : quand des colonnes de la première page n'ont rien à montrer, celles de la page suivante
    /// remontent dans la place libre, dans leur ordre, tant qu'elles tiennent.
    public func pages(where include: (Column) -> Bool = { _ in true }, available: Double? = nil,
                      spacing: Double = IslandPages.columnSpacing) -> [[Column]] {
        let pageNumbers = Set(columns.map(\.page)).sorted()
        var pages = pageNumbers.map { n in columns.filter { $0.page == n && include($0) } }.filter { !$0.isEmpty }
        guard let available, pages.count >= 2 else { return pages }
        var used = pages[0].reduce(0) { $0 + $1.points } + spacing * Double(max(pages[0].count - 1, 0))
        var rest: [Column] = []
        for column in pages[1] {
            let needed = (pages[0].isEmpty ? 0 : spacing) + column.points
            if rest.isEmpty, used + needed <= available {
                pages[0].append(column)
                used += needed
            } else {
                rest.append(column)
            }
        }
        pages[1] = rest
        return pages.filter { !$0.isEmpty }
    }

    // MARK: Édition

    public mutating func hide(_ kind: GeneralColumn) {
        columns.removeAll { $0.kind == kind }
    }

    public mutating func add(_ kind: GeneralColumn, page: Int) {
        guard !columns.contains(where: { $0.kind == kind }) else { return }
        columns.append(Column(kind: kind, page: page))
    }

    /// Place `kind` juste avant `target` (même page que lui) ; target nil : à la fin de la page `page`.
    public mutating func move(_ kind: GeneralColumn, before target: GeneralColumn?, page: Int) {
        guard let from = columns.firstIndex(where: { $0.kind == kind }) else { return }
        var column = columns.remove(at: from)
        column.page = page
        if let target, let to = columns.firstIndex(where: { $0.kind == target }) {
            columns.insert(column, at: to)
        } else if let last = columns.lastIndex(where: { $0.page == page }) {
            columns.insert(column, at: last + 1)
        } else {
            columns.append(column)
        }
    }

    public mutating func update(_ kind: GeneralColumn, _ change: (inout Column) -> Void) {
        guard let i = columns.firstIndex(where: { $0.kind == kind }) else { return }
        change(&columns[i])
    }

    // MARK: Enregistrement

    public var serialized: String {
        (try? String(data: JSONEncoder().encode(self), encoding: .utf8)) ?? ""
    }

    public init?(serialized: String) {
        guard let data = serialized.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(GeneralLayout.self, from: data) else { return nil }
        self = decoded
    }
}


