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

    /// Mots de liaison retirés autour de la date, en français et en anglais
    /// (« le 12 décembre », « pour vendredi », « lundi prochain », « by Friday », « on the 15th », « at noon »).
    static let connectors: Set<String> = ["le", "la", "à", "a", "pour", "avant", "ce", "cet", "cette", "d'ici", "dès", "prochain", "prochaine",
                                          "on", "at", "by", "before", "until", "till", "due"]

    /// Mots qui donnent une heure à l'échéance, même sans chiffre.
    static let timeWords = ["soir", "matin", "midi", "minuit", "après-midi",
                            "tonight", "evening", "morning", "afternoon", "noon", "midnight"]

    /// Les dates relatives (« demain », « in 2 hours ») sont comptées à partir de `now`.
    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> QuickTask? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let found = relative(in: trimmed, now: now, calendar: calendar) ?? detected(in: trimmed, now: now) else {
            return QuickTask(title: clean(trimmed))
        }
        var title = trimmed
        title.removeSubrange(found.range)
        title = clean(title)
        // Rien d'autre que la date : on garde le texte tel quel plutôt qu'un titre vide.
        guard !title.isEmpty else { return QuickTask(title: clean(trimmed)) }
        return QuickTask(title: title, due: found.date, hasTime: found.hasTime)
    }

    private struct Found { let range: Range<String.Index>; let date: Date; let hasTime: Bool }

    /// Ce que reconnaît macOS (« demain à 14h », « next Monday », « Dec 20 at 5:30pm »), dans les deux langues.
    private static func detected(in text: String, now: Date) -> Found? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let match = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              var date = match.date, let range = Range(match.range, in: text) else { return nil }
        // « before Dec 20 », « d'ici vendredi » : macOS rend une période qui commence maintenant ; l'échéance en est la fin.
        if match.duration > 0 { date = date.addingTimeInterval(match.duration) }
        let matched = String(text[range]).lowercased()
        let hasTime = matched.range(of: #"\d\s*(h|:|am|pm)|\b(at|à)\s+\d"#, options: .regularExpression) != nil
            || timeWords.contains { matched.contains($0) }
        return Found(range: range, date: date, hasTime: hasTime)
    }

    /// Ce que macOS ne reconnaît pas : « dans 2 heures » / « in 2 hours », « la semaine prochaine » / « next week »,
    /// « on the 15th » / « … le 15 » (en fin de phrase, pour ne pas confondre avec un numéro).
    private static func relative(in text: String, now: Date, calendar: Calendar) -> Found? {
        func find(_ pattern: String) -> (Range<String.Index>, [String])? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r = Range(m.range, in: text) else { return nil }
            let groups = (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
            return (r, groups)
        }
        // Les jours sans heure tombent à midi, comme ceux reconnus par macOS.
        func noon(_ day: Date) -> Date { calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day }

        if let (r, g) = find(#"\b(?:in|dans)\s+(\d+|an?|one|une?)\s+(minutes?|mins?|hours?|hrs?|heures?|days?|jours?|weeks?|semaines?)\b"#) {
            let n = Int(g[0]) ?? 1
            let unit = g[1].lowercased()
            if unit.hasPrefix("min") { return calendar.date(byAdding: .minute, value: n, to: now).map { Found(range: r, date: $0, hasTime: true) } }
            if unit.hasPrefix("h") { return calendar.date(byAdding: .hour, value: n, to: now).map { Found(range: r, date: $0, hasTime: true) } }
            let days = unit.hasPrefix("w") || unit.hasPrefix("s") ? 7 * n : n
            return calendar.date(byAdding: .day, value: days, to: now).map { Found(range: r, date: noon($0), hasTime: false) }
        }
        if let (r, _) = find(#"\b(?:next week|(?:la\s+)?semaine prochaine)\b"#) {
            // Le lundi de la semaine suivante.
            guard let nextWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: now),
                  let start = calendar.dateInterval(of: .weekOfYear, for: nextWeek)?.start,
                  let monday = calendar.nextDate(after: start.addingTimeInterval(-1), matching: DateComponents(weekday: 2), matchingPolicy: .nextTime)
            else { return nil }
            return Found(range: r, date: noon(monday), hasTime: false)
        }
        if let (r, g) = find(#"\b(?:on\s+)?the\s+(\d{1,2})(?:st|nd|rd|th)\b|\ble\s+(\d{1,2})\s*$"#) {
            guard let day = Int(g[0].isEmpty ? g[1] : g[0]), (1...31).contains(day) else { return nil }
            // Le prochain jour de ce numéro (aujourd'hui compris).
            let today = calendar.startOfDay(for: now)
            guard let date = calendar.component(.day, from: today) == day ? today
                    : calendar.nextDate(after: today, matching: DateComponents(day: day), matchingPolicy: .nextTime) else { return nil }
            return Found(range: r, date: noon(date), hasTime: false)
        }
        return nil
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
