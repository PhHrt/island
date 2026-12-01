import Foundation

/// Tâche tapée dans l'île : « Appeler Marie demain à 14h » donne le titre « Appeler Marie » et une échéance
/// demain à 14 h. Sans date reconnue, la tâche part sans échéance, comme une dictée Siri dans l'Inbox.
public struct QuickTask: Equatable, Sendable {
    public let title: String
    public let due: Date?
    /// Vrai si une heure a été donnée (« à 14h », « ce soir ») ; sinon l'échéance est un jour entier.
    public let hasTime: Bool

    public init(title: String, due: Date? = nil, hasTime: Bool = false) {
        self.title = title
        self.due = due
        self.hasTime = hasTime
    }

    /// Mots de liaison retirés autour de la date (« le 12 décembre », « pour vendredi », « lundi prochain »).
    static let connectors: Set<String> = ["le", "la", "à", "a", "pour", "avant", "ce", "cet", "cette", "d'ici", "dès", "prochain", "prochaine"]

    /// Les dates relatives (« demain ») sont comptées à partir de maintenant.
    public static func parse(_ text: String) -> QuickTask? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let match = detector.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let date = match.date, let range = Range(match.range, in: trimmed) else {
            return QuickTask(title: clean(trimmed))
        }
        let matched = String(trimmed[range]).lowercased()
        let hasTime = matched.range(of: #"\d\s*(h|:)"#, options: .regularExpression) != nil
            || ["soir", "matin", "midi", "minuit", "après-midi"].contains { matched.contains($0) }
        var title = trimmed
        title.removeSubrange(range)
        title = clean(title)
        // Rien d'autre que la date : on garde le texte tel quel plutôt qu'un titre vide.
        guard !title.isEmpty else { return QuickTask(title: clean(trimmed)) }
        return QuickTask(title: title, due: date, hasTime: hasTime)
    }

    /// Retire les mots de liaison laissés en bord de phrase et les espaces en trop, met une majuscule.
    static func clean(_ text: String) -> String {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        while let last = words.last, connectors.contains(last.lowercased()) || last.allSatisfy({ ",;:-–".contains($0) }) {
            words.removeLast()
        }
        while let first = words.first, connectors.contains(first.lowercased()) || first.allSatisfy({ ",;:-–".contains($0) }) {
            words.removeFirst()
        }
        // « Mail à Eric prochain » (« lundi prochain » coupé en deux) : on retire le mot isolé.
        words.removeAll { ["prochain", "prochaine"].contains($0.lowercased()) }
        var title = words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–"))
        if let first = title.first { title = first.uppercased() + title.dropFirst() }
        return title
    }
}
