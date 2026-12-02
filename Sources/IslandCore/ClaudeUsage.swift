import Foundation

/// Quota d'abonnement Claude (Pro, Max) : fenêtre de 5 heures et fenêtre de 7 jours.
/// Les chiffres viennent de la ligne d'état de Claude Code (`rate_limits`), relayée par scripts/agent-statusline.pl.
public struct ClaudeUsage: Equatable, Sendable {
    public struct Window: Equatable, Sendable {
        /// Pourcentage consommé, de 0 à 100.
        public let percent: Double
        public let resetsAt: Date

        public init(percent: Double, resetsAt: Date) {
            self.percent = min(max(percent, 0), 100)
            self.resetsAt = resetsAt
        }
    }

    public let fiveHour: Window?
    public let sevenDay: Window?
    /// Moment où Claude Code a donné ces chiffres.
    public let updatedAt: Date

    public init(fiveHour: Window?, sevenDay: Window?, updatedAt: Date) {
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
        self.updatedAt = updatedAt
    }

    /// Fichier écrit par le script de ligne d'état : `{"at": <s>, "rate_limits": {...}}`.
    public static var fileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Phare/agent/usage.json")
    }

    public static func parse(_ data: Data) -> ClaudeUsage? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let limits = json["rate_limits"] as? [String: Any] else { return nil }
        func number(_ any: Any?) -> Double? { (any as? NSNumber)?.doubleValue }
        func window(_ key: String) -> Window? {
            guard let w = limits[key] as? [String: Any], let p = number(w["used_percentage"]),
                  let r = number(w["resets_at"]) else { return nil }
            return Window(percent: p, resetsAt: Date(timeIntervalSince1970: r))
        }
        let usage = ClaudeUsage(fiveHour: window("five_hour"), sevenDay: window("seven_day"),
                                updatedAt: Date(timeIntervalSince1970: number(json["at"]) ?? 0))
        return usage.fiveHour == nil && usage.sevenDay == nil ? nil : usage
    }

    /// Ce qui reste valable à `now` : une fenêtre dont l'heure de remise à zéro est passée est repartie de zéro,
    /// on ne la montre plus (Claude Code fait de même).
    public func current(at now: Date) -> ClaudeUsage? {
        let five = fiveHour.flatMap { $0.resetsAt > now ? $0 : nil }
        let seven = sevenDay.flatMap { $0.resetsAt > now ? $0 : nil }
        guard five != nil || seven != nil else { return nil }
        return ClaudeUsage(fiveHour: five, sevenDay: seven, updatedAt: updatedAt)
    }

    /// Seuils d'alerte (en %) franchis entre deux relevés de la fenêtre de 5 heures : on prévient une fois par seuil.
    public static let alertThresholds: [Double] = [80, 95]

    public static func crossedThreshold(from old: Window?, to new: Window?) -> Double? {
        guard let new else { return nil }
        // Nouvelle fenêtre (remise à zéro entre-temps) : on repart de zéro.
        let before = old.flatMap { $0.resetsAt == new.resetsAt ? $0.percent : nil } ?? 0
        return alertThresholds.last { before < $0 && new.percent >= $0 }
    }

    /// « dans 2 h 10 », « dans 25 min », ou « jeu. 09:00 » au-delà de 24 heures.
    public static func resetLabel(_ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let seconds = max(0, date.timeIntervalSince(now))
        if seconds < 3600 { return String(localized: "dans \(max(1, Int((seconds / 60).rounded(.up)))) min") }
        if seconds < 24 * 3600 {
            let minutes = Int((seconds / 60).rounded(.up))
            let m = minutes % 60
            return m == 0 ? String(localized: "dans \(minutes / 60) h") : String(localized: "dans \(minutes / 60) h \(String(format: "%02d", m))")
        }
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "EEE HH:mm"
        return f.string(from: date)
    }
}
