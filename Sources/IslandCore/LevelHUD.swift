import Foundation

/// Affichage du volume ou de la luminosité sous l'encoche quand ils changent.
public struct LevelHUD: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case volume, brightness
    }

    public let kind: Kind
    /// De 0 à 1.
    public let level: Double
    public let muted: Bool

    public init(kind: Kind, level: Double, muted: Bool = false) {
        self.kind = kind
        self.level = min(max(level, 0), 1)
        self.muted = muted
    }

    /// Combien de temps l'affichage reste après le dernier changement.
    public static let duration: TimeInterval = 1.6

    public var percent: Int { Int((level * 100).rounded()) }

    public var symbol: String {
        switch kind {
        case .volume:
            if muted || level < 0.005 { return "speaker.slash.fill" }
            if level < 0.34 { return "speaker.wave.1.fill" }
            if level < 0.67 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        case .brightness:
            return level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        }
    }

    public var label: String { kind == .volume && muted ? String(localized: "Muet") : "\(percent) %" }
}

/// Décide quand montrer l'affichage : seulement sur un vrai changement, jamais à la première lecture
/// (lancement de Phare, changement de sortie audio, branchement d'un écran).
public struct LevelWatcher: Equatable, Sendable {
    private var last: Double?
    private var lastMuted: Bool?
    /// Écart minimal pris pour un changement (évite les petites variations de la luminosité automatique).
    public let tolerance: Double

    public init(tolerance: Double = 0.004) {
        self.tolerance = tolerance
    }

    /// Nouvelle lecture ; vrai s'il faut montrer l'affichage.
    public mutating func update(level: Double, muted: Bool = false) -> Bool {
        defer { last = level; lastMuted = muted }
        guard let last, let lastMuted else { return false }
        return abs(level - last) > tolerance || muted != lastMuted
    }

    /// Oublie la dernière lecture (par exemple : autre sortie audio), sans rien montrer à la suivante.
    public mutating func reset() {
        last = nil
        lastMuted = nil
    }
}
