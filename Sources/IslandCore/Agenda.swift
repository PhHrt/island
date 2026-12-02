import Foundation

/// Un événement d'agenda, réduit à ce que l'île affiche (rempli depuis EventKit par l'app).
public struct AgendaEvent: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var calendar: String
    /// Lien de visio trouvé dans l'URL, le lieu ou les notes de l'événement.
    public var meetingURL: URL?

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool = false,
                calendar: String = "", meetingURL: URL? = nil) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendar = calendar
        self.meetingURL = meetingURL
    }
}

/// Un rappel (app Rappels), réduit à ce que l'île affiche.
public struct AgendaTask: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var due: Date?
    /// Faux si l'échéance n'a qu'une date, sans heure.
    public var hasTime: Bool
    public var list: String

    public init(id: String, title: String, due: Date?, hasTime: Bool, list: String = "") {
        self.id = id
        self.title = title
        self.due = due
        self.hasTime = hasTime
        self.list = list
    }
}

public enum Agenda {
    /// Délai avant une réunion pour l'annoncer par un toast.
    public static let announceLead: TimeInterval = 5 * 60
    /// Au-delà, la prochaine réunion n'est plus affichée (on ne montre pas celle de demain matin à 18 h).
    public static let horizon: TimeInterval = 12 * 3600

    /// Réunion à afficher : celle en cours (la plus récente commencée), sinon la prochaine dans l'horizon.
    /// Les événements « toute la journée » (fériés, anniversaires) sont ignorés.
    public static func current(among events: [AgendaEvent], now: Date) -> AgendaEvent? {
        let timed = events.filter { !$0.isAllDay && $0.end > now }
        if let running = timed.filter({ $0.start <= now }).max(by: { $0.start < $1.start }) {
            // Une réunion qui commence dans moins de 5 min passe devant celle qui se termine.
            if let next = timed.filter({ $0.start > now }).min(by: { $0.start < $1.start }),
               next.start.timeIntervalSince(now) <= announceLead {
                return next
            }
            return running
        }
        return timed.filter { $0.start > now && $0.start.timeIntervalSince(now) <= horizon }
            .min { $0.start < $1.start }
    }

    /// Réunion à annoncer maintenant (commence dans les 5 min et pas encore annoncée).
    public static func toAnnounce(among events: [AgendaEvent], now: Date, announced: Set<String>) -> AgendaEvent? {
        events.filter {
            !$0.isAllDay && !announced.contains(announceKey($0)) && $0.start > now
                && $0.start.timeIntervalSince(now) <= announceLead
        }.min { $0.start < $1.start }
    }

    /// Clé d'annonce : un événement déplacé à une autre heure sera annoncé de nouveau.
    public static func announceKey(_ event: AgendaEvent) -> String {
        "\(event.id)@\(Int(event.start.timeIntervalSince1970))"
    }

    /// « dans 8 min », « dans 1 h 05 », « à 16:30 », « en cours, fin 15:30 ».
    public static func countdown(to event: AgendaEvent, now: Date, calendar: Calendar = .current) -> String {
        if event.start <= now {
            return String(localized: "en cours, fin \(clock(event.end, calendar: calendar))")
        }
        let minutes = Int((event.start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 1 { return String(localized: "dans 1 min") }
        if minutes < 60 { return String(localized: "dans \(minutes) min") }
        if minutes < 180 { return String(localized: "dans \(minutes / 60) h \(String(format: "%02d", minutes % 60))") }
        return String(localized: "à \(clock(event.start, calendar: calendar))")
    }

    /// Minutes restantes avant le début (au moins 1), pour le toast.
    public static func minutesUntil(_ event: AgendaEvent, now: Date) -> Int {
        max(1, Int((event.start.timeIntervalSince(now) / 60).rounded(.up)))
    }

    static func clock(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// Rappels à afficher : en retard ou dus aujourd'hui, les plus urgents d'abord.
    /// Un rappel sans heure compte pour toute la journée et passe après ceux qui ont une heure.
    public static func dueToday(_ tasks: [AgendaTask], now: Date, calendar: Calendar = .current) -> [AgendaTask] {
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return tasks.filter { ($0.due ?? .distantFuture) < endOfDay }
            .sorted { a, b in
                let da = a.due ?? .distantFuture, db = b.due ?? .distantFuture
                let dayA = calendar.startOfDay(for: da), dayB = calendar.startOfDay(for: db)
                if dayA != dayB { return dayA < dayB }          // en retard d'abord
                if a.hasTime != b.hasTime { return a.hasTime }  // à heure fixe avant « dans la journée »
                return da < db
            }
    }

    /// Vrai si le rappel est en retard (heure passée, ou jour passé pour un rappel sans heure).
    public static func isOverdue(_ task: AgendaTask, now: Date, calendar: Calendar = .current) -> Bool {
        guard let due = task.due else { return false }
        return task.hasTime ? due < now : calendar.startOfDay(for: due) < calendar.startOfDay(for: now)
    }
}

/// Lien de visio (Meet, Teams, Zoom, Webex, Whereby, FaceTime) trouvé dans les champs d'un événement.
public enum MeetingLink {
    private static let hosts = [
        "meet.google.com", "teams.microsoft.com", "teams.live.com", "zoom.us", "webex.com",
        "whereby.com", "facetime.apple.com",
    ]

    public static func find(in fields: [String?]) -> URL? {
        for field in fields.compactMap({ $0 }) {
            guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
                return nil
            }
            let range = NSRange(field.startIndex..., in: field)
            for match in detector.matches(in: field, range: range) {
                guard let url = match.url, let host = url.host?.lowercased(),
                      url.scheme == "https" || url.scheme == "http" else { continue }
                if hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return url }
            }
        }
        return nil
    }
}
