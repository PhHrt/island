import Foundation

/// Gestes à deux doigts sur l'île (trackpad) : un seul geste reconnu par glissement, quand le mouvement
/// a assez avancé dans une direction franche.
public struct IslandSwipe: Equatable, Sendable {
    /// Sens du mouvement des doigts.
    public enum Direction: Equatable, Sendable {
        case left, right, up, down
    }

    public enum Phase: Equatable, Sendable {
        case began, changed, ended
    }

    /// Distance à parcourir (en points) avant de reconnaître le geste.
    public static let threshold: Double = 36
    /// Un axe doit dominer l'autre de ce facteur, sinon le geste est ambigu et ignoré.
    public static let dominance: Double = 1.6

    private var dx: Double = 0
    private var dy: Double = 0
    /// Un geste a déjà été reconnu pour ce glissement : on attend que les doigts se lèvent.
    private var fired = false

    public init() {}

    /// Ajoute un mouvement des doigts (x vers la droite, y vers le bas) ; renvoie le geste quand il est reconnu.
    public mutating func feed(dx: Double, dy: Double, phase: Phase) -> Direction? {
        if phase == .began { reset() }
        defer { if phase == .ended { reset() } }
        guard !fired else { return nil }
        self.dx += dx
        self.dy += dy
        guard let direction = Self.direction(dx: self.dx, dy: self.dy) else { return nil }
        fired = true
        return direction
    }

    public mutating func reset() {
        dx = 0
        dy = 0
        fired = false
    }

    static func direction(dx: Double, dy: Double) -> Direction? {
        let ax = abs(dx), ay = abs(dy)
        if ax >= threshold, ax >= ay * dominance { return dx > 0 ? .right : .left }
        if ay >= threshold, ay >= ax * dominance { return dy > 0 ? .down : .up }
        return nil
    }

    /// Mouvement des doigts à partir des valeurs du trackpad. Avec le défilement naturel (réglage par défaut
    /// de macOS), le contenu suit les doigts ; sinon les valeurs sont inversées.
    public static func fingerDelta(scrollX: Double, scrollY: Double, natural: Bool) -> (dx: Double, dy: Double) {
        natural ? (scrollX, scrollY) : (-scrollX, -scrollY)
    }
}
