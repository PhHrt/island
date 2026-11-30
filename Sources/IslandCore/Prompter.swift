import Foundation

/// Défilement du prompteur : une position de départ, une vitesse, et l'instant où le défilement a repris.
/// La position se calcule à la demande, ce qui permet de l'afficher à chaque image sans minuterie.
public struct PrompterClock: Equatable, Sendable {
    /// Vitesse en points par seconde.
    public private(set) var speed: Double
    /// Position (en points depuis le haut du texte) au moment de la dernière pause ou reprise.
    public private(set) var baseOffset: Double = 0
    /// Instant de reprise ; nil en pause. Peut être dans le futur (délai avant de démarrer).
    public private(set) var startedAt: Date?

    public static let speedRange: ClosedRange<Double> = 10...150
    public static let speedStep: Double = 10
    public static let defaultSpeed: Double = 40

    public init(speed: Double = PrompterClock.defaultSpeed) {
        self.speed = Self.clampSpeed(speed)
    }

    public var isRunning: Bool { startedAt != nil }

    /// Position à l'instant `date`, bornée entre le début et la fin du texte.
    public func offset(at date: Date, maxOffset: Double) -> Double {
        var value = baseOffset
        if let startedAt { value += speed * max(0, date.timeIntervalSince(startedAt)) }
        return min(max(0, value), max(0, maxOffset))
    }

    /// Vrai quand le texte est arrivé au bout.
    public func isFinished(at date: Date, maxOffset: Double) -> Bool {
        maxOffset > 0 && offset(at: date, maxOffset: maxOffset) >= maxOffset
    }

    /// Démarre ou reprend, éventuellement après un délai (le temps de regarder la caméra).
    public mutating func play(at date: Date, after delay: TimeInterval = 0) {
        guard startedAt == nil else { return }
        startedAt = date.addingTimeInterval(delay)
    }

    public mutating func pause(at date: Date, maxOffset: Double) {
        baseOffset = offset(at: date, maxOffset: maxOffset)
        startedAt = nil
    }

    public mutating func toggle(at date: Date, maxOffset: Double) {
        if isRunning {
            pause(at: date, maxOffset: maxOffset)
        } else {
            // Arrivé au bout : on repart du début.
            if isFinished(at: date, maxOffset: maxOffset) { baseOffset = 0 }
            play(at: date)
        }
    }

    /// Déplacement à la main (molette, trackpad) ; le défilement continue ensuite depuis la nouvelle position.
    public mutating func nudge(by delta: Double, at date: Date, maxOffset: Double) {
        let running = isRunning
        let target = offset(at: date, maxOffset: maxOffset) + delta
        baseOffset = min(max(0, target), max(0, maxOffset))
        startedAt = running ? max(date, startedAt ?? date) : nil
    }

    /// Change la vitesse sans faire sauter le texte.
    public mutating func setSpeed(_ newSpeed: Double, at date: Date, maxOffset: Double) {
        let running = isRunning
        let pending = startedAt.map { $0 > date } ?? false
        if !pending { baseOffset = offset(at: date, maxOffset: maxOffset) }
        speed = Self.clampSpeed(newSpeed)
        if running, !pending { startedAt = date }
    }

    public mutating func restart(at date: Date) {
        baseOffset = 0
        startedAt = startedAt == nil ? nil : date
    }

    public static func clampSpeed(_ speed: Double) -> Double {
        min(max(speed, speedRange.lowerBound), speedRange.upperBound)
    }
}

/// Texte du prompteur, nettoyé pour la lecture.
public enum PrompterScript {
    /// Retire les espaces en trop et ne garde qu'une ligne vide entre deux paragraphes.
    public static func clean(_ text: String) -> String {
        var paragraphs: [String] = []
        var current: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if !current.isEmpty { paragraphs.append(current.joined(separator: "\n")); current = [] }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { paragraphs.append(current.joined(separator: "\n")) }
        return paragraphs.joined(separator: "\n\n")
    }

    public static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    /// Durée de lecture à voix haute, en minutes arrondies (au moins 1), à 140 mots par minute.
    public static func readingMinutes(_ text: String, wordsPerMinute: Double = 140) -> Int {
        let words = wordCount(text)
        guard words > 0 else { return 0 }
        return max(1, Int((Double(words) / wordsPerMinute).rounded()))
    }
}
