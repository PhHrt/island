import Foundation

/// Météo de vol : METAR et TAF (aviationweather.gov, gratuit, sans clé) comparés aux minima de l'élève pilote,
/// pour le prochain vol repéré dans l'agenda. Même logique que l'outil `meteo_vol` de Portal.
/// C'est un avis indicatif : la décision de voler revient à l'instructeur.
public enum FlightWeather {
    // MARK: Réglages

    /// Minima personnels de l'élève (défauts de Portal ; le profil Portal peut les préciser).
    public struct Minima: Equatable, Sendable {
        public var maxWind: Double = 15
        public var maxGust: Double = 20
        public var maxCrosswind: Double = 10
        public var minVisibilityKm: Double = 8
        public var minCeilingFt: Int = 2000
        public var forbidden: [String] = ["TS", "CB", "FG", "FZ", "SN", "GR", "+RA", "SQ"]

        public init() {}
    }

    /// Terrain, terrains à METAR, terrain voisin à TAF, pistes, et comment reconnaître un vol dans l'agenda.
    public struct Config: Equatable, Sendable {
        public var aerodrome: String
        public var metarStations: [String]
        public var tafStation: String
        /// Orientations des pistes en degrés (07/25 → 70 et 250), pour le vent de travers.
        public var runways: [Double]
        public var calendars: [String]
        /// Expressions régulières, sans tenir compte de la casse.
        public var patterns: [String]
        public var minima: Minima

        public init(aerodrome: String = "", metarStations: [String] = [], tafStation: String = "", runways: [Double] = [],
                    calendars: [String] = [], patterns: [String] = [], minima: Minima = Minima()) {
            self.aerodrome = aerodrome
            self.metarStations = metarStations
            self.tafStation = tafStation
            self.runways = runways
            self.calendars = calendars
            self.patterns = patterns
            self.minima = minima
        }

        public var isUsable: Bool { !tafStation.isEmpty && !metarStations.isEmpty && !calendars.isEmpty }
    }

    /// Motifs généraux d'un vol (ceux de Portal), complétés par ceux du profil.
    public static let generalPatterns = [
        #"a[ée]ro.?club"#, #"\bvol\b"#, #"\bF-[A-Z]{4}\b"#, #"\bF[A-Z]{4}\b"#, #"\bDR ?4\d\d\b"#,
        #"\ble[çc]on\b"#, #"tour de piste"#, #"\binstruct"#,
    ]

    /// Lit la section `aviation` du profil Portal (~/.portal/profil.json). nil si elle manque.
    public static func config(fromPortalProfile data: Data) -> Config? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let a = root["aviation"] as? [String: Any] else { return nil }
        var minima = Minima()
        if let m = a["minima"] as? [String: Any] {
            if let v = m["vent_max_kt"] as? Double { minima.maxWind = v }
            if let v = m["rafales_max_kt"] as? Double { minima.maxGust = v }
            if let v = m["travers_max_kt"] as? Double { minima.maxCrosswind = v }
            if let v = m["visibilite_min_km"] as? Double { minima.minVisibilityKm = v }
            if let v = m["plafond_min_ft"] as? Int { minima.minCeilingFt = v }
            if let v = m["phenomenes_interdits"] as? [String] { minima.forbidden = v }
        }
        return Config(aerodrome: a["aerodrome"] as? String ?? "",
                      metarStations: a["terrains_metar"] as? [String] ?? [],
                      tafStation: a["terrain_taf"] as? String ?? "",
                      runways: (a["pistes"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.doubleValue },
                      calendars: a["calendriers_vols"] as? [String] ?? [],
                      patterns: generalPatterns + (a["motifs_vol"] as? [String] ?? []),
                      minima: minima)
    }

    /// Un événement est un vol s'il est dans un calendrier de vols et que son titre, lieu ou notes contient un motif.
    public static func isFlight(calendar: String, texts: [String?], config: Config) -> Bool {
        guard config.calendars.contains(where: { $0.caseInsensitiveCompare(calendar) == .orderedSame }) else { return false }
        let text = texts.compactMap { $0 }.joined(separator: "\n")
        return config.patterns.contains { p in
            text.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    // MARK: Données de l'API

    /// Valeur qui arrive tantôt en nombre, tantôt en texte (« VRB », « 6+ », « »).
    public enum Value: Decodable, Equatable, Sendable {
        case number(Double), text(String)

        public init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let d = try? c.decode(Double.self) { self = .number(d) } else { self = .text(try c.decode(String.self)) }
        }

        var number: Double? {
            switch self {
            case .number(let d): d
            case .text(let s): Double(s.trimmingCharacters(in: CharacterSet(charactersIn: "+ ")))
            }
        }
    }

    public struct Cloud: Decodable, Equatable, Sendable {
        public var cover: String?
        public var base: Int?
        public var type: String?

        public init(cover: String?, base: Int?, type: String? = nil) {
            self.cover = cover
            self.base = base
            self.type = type
        }
    }

    /// Conditions communes à un METAR et à une période de TAF.
    public struct Conditions: Decodable, Equatable, Sendable {
        public var wdir: Value?
        public var wspd: Double?
        public var wgst: Double?
        public var visib: Value?
        public var clouds: [Cloud]?
        public var wxString: String?
        public var vertVis: Int?

        public init(wdir: Value? = nil, wspd: Double? = nil, wgst: Double? = nil, visib: Value? = nil,
                    clouds: [Cloud]? = nil, wxString: String? = nil, vertVis: Int? = nil) {
            self.wdir = wdir
            self.wspd = wspd
            self.wgst = wgst
            self.visib = visib
            self.clouds = clouds
            self.wxString = wxString
            self.vertVis = vertVis
        }
    }

    public struct Metar: Decodable, Equatable, Sendable {
        public var icaoId: String
        public var rawOb: String?
        public var obsTime: Double?
        public var conditions: Conditions

        enum CodingKeys: String, CodingKey { case icaoId, rawOb, obsTime }

        public init(icaoId: String, rawOb: String?, obsTime: Double? = nil, conditions: Conditions) {
            self.icaoId = icaoId
            self.rawOb = rawOb
            self.obsTime = obsTime
            self.conditions = conditions
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            icaoId = try c.decode(String.self, forKey: .icaoId)
            rawOb = try c.decodeIfPresent(String.self, forKey: .rawOb)
            obsTime = try c.decodeIfPresent(Double.self, forKey: .obsTime)
            conditions = try Conditions(from: decoder)
        }
    }

    public struct Period: Decodable, Equatable, Sendable {
        public var timeFrom: Double
        public var timeTo: Double
        public var fcstChange: String?
        public var probability: Int?
        public var conditions: Conditions

        enum CodingKeys: String, CodingKey { case timeFrom, timeTo, fcstChange, probability }

        public init(timeFrom: Double, timeTo: Double, fcstChange: String? = nil, probability: Int? = nil, conditions: Conditions) {
            self.timeFrom = timeFrom
            self.timeTo = timeTo
            self.fcstChange = fcstChange
            self.probability = probability
            self.conditions = conditions
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            timeFrom = try c.decode(Double.self, forKey: .timeFrom)
            timeTo = try c.decode(Double.self, forKey: .timeTo)
            fcstChange = try c.decodeIfPresent(String.self, forKey: .fcstChange)
            probability = try c.decodeIfPresent(Int.self, forKey: .probability)
            conditions = try Conditions(from: decoder)
        }

        /// BASE, FM, BECMG, TEMPO ou PROB.
        public var kind: String { fcstChange ?? "BASE" }
    }

    public struct Taf: Decodable, Equatable, Sendable {
        public var rawTAF: String?
        public var validTimeFrom: Double?
        public var validTimeTo: Double?
        public var fcsts: [Period]

        public init(rawTAF: String?, validTimeFrom: Double?, validTimeTo: Double?, fcsts: [Period]) {
            self.rawTAF = rawTAF
            self.validTimeFrom = validTimeFrom
            self.validTimeTo = validTimeTo
            self.fcsts = fcsts
        }
    }

    public static func metarURL(_ stations: [String]) -> URL {
        URL(string: "https://aviationweather.gov/api/data/metar?ids=\(stations.joined(separator: ","))&format=json")!
    }

    public static func tafURL(_ station: String) -> URL {
        URL(string: "https://aviationweather.gov/api/data/taf?ids=\(station)&format=json")!
    }

    // MARK: Calcul

    static let kmPerStatuteMile = 1.609

    /// Visibilité en km (l'API la donne en miles terrestres ; « 6+ » = 10 km ou plus).
    public static func visibilityKm(_ c: Conditions) -> Double? {
        c.visib?.number.map { ($0 * kmPerStatuteMile * 10).rounded() / 10 }
    }

    /// Plafond : base de la plus basse couche BKN, OVC ou OVX (ou visibilité verticale).
    public static func ceiling(_ c: Conditions) -> Int? {
        var bases = (c.clouds ?? []).filter { ["BKN", "OVC", "OVX"].contains($0.cover ?? "") }.compactMap(\.base)
        if let vv = c.vertVis { bases.append(vv) }
        return bases.min()
    }

    /// Plus petite composante de vent de travers sur les pistes. Vent variable ou de direction inconnue :
    /// tout le vent est compté de travers (jamais « pas de travers » par défaut). 0° est le vent du nord.
    public static func crosswind(direction: Value?, speed: Double, runways: [Double]) -> Double {
        guard speed > 0 else { return 0 }
        guard case .number(let d) = direction, !runways.isEmpty else { return speed.rounded() }
        let rad = Double.pi / 180
        return runways.map { abs(speed * sin((d - $0) * rad)) }.min()!.rounded()
    }

    /// Dépassements des minima, en français court (« vent 18 kt > 15 »).
    public static func issues(_ c: Conditions, raw: String? = nil, config: Config) -> [String] {
        let m = config.minima
        var out: [String] = []
        let wspd = c.wspd ?? 0, wgst = c.wgst ?? 0
        if wspd > m.maxWind { out.append(String(localized: "vent \(Int(wspd)) kt > \(Int(m.maxWind))")) }
        if wgst > m.maxGust { out.append(String(localized: "rafales \(Int(wgst)) kt > \(Int(m.maxGust))")) }
        let cross = crosswind(direction: c.wdir, speed: max(wspd, wgst), runways: config.runways)
        if cross > m.maxCrosswind { out.append(String(localized: "travers \(Int(cross)) kt > \(Int(m.maxCrosswind))")) }
        if let vis = visibilityKm(c), vis < m.minVisibilityKm {
            out.append(String(localized: "visibilité \(vis.formatted(.number.precision(.fractionLength(0...1)))) km < \(Int(m.minVisibilityKm))"))
        }
        if let ceil = ceiling(c), ceil < m.minCeilingFt { out.append(String(localized: "plafond \(ceil) ft < \(m.minCeilingFt)")) }
        let wx = c.wxString ?? ""
        let cb = (c.clouds ?? []).contains { $0.type == "CB" } || (raw ?? "").contains("CB")
        for p in m.forbidden where wx.contains(p) || (p == "CB" && cb) {
            out.append(phenomenonLabel(p))
        }
        return out
    }

    static func phenomenonLabel(_ code: String) -> String {
        switch code {
        case "TS": String(localized: "orage")
        case "CB": String(localized: "cumulonimbus")
        case "FG": String(localized: "brouillard")
        case "FZ": String(localized: "givrant")
        case "SN": String(localized: "neige")
        case "GR": String(localized: "grêle")
        case "+RA": String(localized: "forte pluie")
        case "SQ": String(localized: "grains")
        default: code
        }
    }

    /// Le TAF couvre-t-il tout le vol ? Validité et périodes complètes (vent et visibilité), sans trou.
    /// BASE et FM décrivent le temps en entier ; BECMG aussi dans cette API, qui y reporte les valeurs inchangées.
    /// TEMPO et PROB ne sont que des variations possibles. Renvoie la raison si non.
    public static func coverage(_ taf: Taf?, from t1: Double, to t2: Double) -> String? {
        guard let taf else { return String(localized: "pas de TAF") }
        guard let from = taf.validTimeFrom, let to = taf.validTimeTo else { return String(localized: "TAF sans période de validité") }
        guard from <= t1 else { return String(localized: "le TAF ne couvre pas le début du vol") }
        guard t1 < to else { return String(localized: "prévision pas encore publiée pour ce vol") }
        guard to >= t2 else { return String(localized: "prévision pas encore publiée pour toute la durée du vol") }
        let bases = taf.fcsts
            .filter { ["BASE", "FM", "BECMG"].contains($0.kind) && $0.timeFrom < t2 && $0.timeTo > t1 }
            .filter { $0.kind != "BECMG" || complete($0) }
            .sorted { $0.timeFrom < $1.timeFrom }
        if bases.contains(where: { !complete($0) }) { return String(localized: "prévision incomplète (vent ou visibilité absents)") }
        var cursor = t1
        for p in bases {
            if p.timeFrom > cursor { break }
            cursor = max(cursor, p.timeTo)
        }
        return cursor < t2 ? String(localized: "aucune prévision complète pour une partie du vol") : nil
    }

    static func complete(_ p: Period) -> Bool {
        p.conditions.wspd != nil && p.conditions.visib?.number != nil
    }

    public enum Verdict: String, Equatable, Sendable {
        /// Tout le vol est couvert et dans les minima.
        case good
        /// Une variation possible (TEMPO, PROB) sort des minima.
        case marginal
        /// Le temps prévu (BASE, FM, BECMG) sort des minima.
        case bad
        /// Pas de prévision sur tout le vol : dans le doute, jamais « vert ».
        case unknown

        public var label: String {
            switch self {
            case .good: String(localized: "Dans tes minima")
            case .marginal: String(localized: "Limite")
            case .bad: String(localized: "Hors minima")
            case .unknown: String(localized: "Inconnu")
            }
        }
    }

    public struct PeriodIssue: Equatable, Sendable {
        public var kind: String
        public var probability: Int?
        public var from: Date
        public var to: Date
        public var issues: [String]
    }

    public struct Briefing: Equatable, Sendable {
        public var verdict: Verdict
        /// Pourquoi « inconnu ».
        public var reason: String?
        /// Périodes du TAF pendant le vol qui sortent des minima.
        public var periods: [PeriodIssue]
        /// Dernier METAR de chaque terrain, avec ses dépassements.
        public var metars: [(station: String, raw: String, issues: [String])]
        public var rawTAF: String?

        public static func == (a: Briefing, b: Briefing) -> Bool {
            a.verdict == b.verdict && a.reason == b.reason && a.periods == b.periods && a.rawTAF == b.rawTAF
                && a.metars.map(\.raw) == b.metars.map(\.raw)
        }

        /// Ce qui ne va pas, en une ligne : d'abord le temps prévu, puis les variations possibles.
        public var summary: String {
            if verdict == .unknown { return reason ?? String(localized: "pas de prévision") }
            let sorted = periods.sorted { rank($0.kind) < rank($1.kind) }
            var seen: [String] = []
            for p in sorted {
                for i in p.issues where !seen.contains(i) {
                    seen.append(["TEMPO", "PROB"].contains(where: p.kind.hasPrefix) ? "\(i) (\(p.kind == "TEMPO" ? String(localized: "temporaire") : String(localized: "possible")))" : i)
                }
            }
            return seen.isEmpty ? String(localized: "vent, visibilité et plafond dans tes minima") : seen.prefix(3).joined(separator: " · ")
        }

        private func rank(_ kind: String) -> Int { ["BASE", "FM", "BECMG"].contains(kind) ? 0 : 1 }
    }

    /// Avis pour un vol [start, end]. Pur.
    public static func evaluate(metars: [Metar], taf: Taf?, start: Date, end: Date, config: Config) -> Briefing {
        let t1 = start.timeIntervalSince1970, t2 = end.timeIntervalSince1970
        let periods: [PeriodIssue] = (taf?.fcsts ?? [])
            .filter { $0.timeFrom < t2 && $0.timeTo > t1 }
            .compactMap { p in
                let found = issues(p.conditions, config: config)
                return found.isEmpty ? nil : PeriodIssue(kind: p.kind, probability: p.probability,
                                                          from: Date(timeIntervalSince1970: p.timeFrom),
                                                          to: Date(timeIntervalSince1970: p.timeTo), issues: found)
            }
        let reason = coverage(taf, from: t1, to: t2)
        let verdict: Verdict
        if periods.contains(where: { ["BASE", "FM", "BECMG"].contains($0.kind) }) {
            verdict = .bad
        } else if !periods.isEmpty {
            verdict = .marginal
        } else if reason != nil {
            verdict = .unknown
        } else {
            verdict = .good
        }
        let latest = Dictionary(grouping: metars, by: \.icaoId).compactMap { $0.value.max { ($0.obsTime ?? 0) < ($1.obsTime ?? 0) } }
        let order = config.metarStations
        let metarLines = latest
            .sorted { (order.firstIndex(of: $0.icaoId) ?? 99) < (order.firstIndex(of: $1.icaoId) ?? 99) }
            .map { (station: $0.icaoId, raw: $0.rawOb ?? "", issues: issues($0.conditions, raw: $0.rawOb, config: config)) }
        return Briefing(verdict: verdict, reason: verdict == .unknown ? reason : nil, periods: periods,
                        metars: metarLines, rawTAF: taf?.rawTAF)
    }

    /// Le prochain vol à montrer : en cours ou qui commence dans les 48 heures.
    public static let lookahead: TimeInterval = 48 * 3600
    /// Le prochain vol reste affiché jusqu'à 30 jours à l'avance, sans météo tant qu'elle n'est pas publiée.
    public static let displayHorizon: TimeInterval = 30 * 24 * 3600

    /// Avis d'un vol trop lointain pour avoir une prévision (le TAF couvre environ 30 heures) : rien n'est lu sur le réseau.
    public static var notYetForecast: Briefing {
        Briefing(verdict: .unknown, reason: String(localized: "prévision publiée environ 30 h avant le vol"),
                 periods: [], metars: [], rawTAF: nil)
    }

    /// « aujourd'hui 14:00 », « demain 11:00 », « jeu. 11:00 », « en cours ».
    public static func whenLabel(start: Date, end: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        if start <= now, end > now { return String(localized: "en cours") }
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "HH:mm"
        let time = f.string(from: start)
        if calendar.isDate(start, inSameDayAs: now) { return String(localized: "aujourd'hui \(time)") }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(start, inSameDayAs: tomorrow) {
            return String(localized: "demain \(time)")
        }
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        // Au-delà d'une semaine, le jour seul est ambigu : on ajoute la date (« sam. 13 déc. »).
        let farAway = start.timeIntervalSince(now) > 6 * 24 * 3600
        let day = start.formatted(farAway ? style.weekday(.abbreviated).day().month(.abbreviated) : style.weekday(.abbreviated))
        return "\(day) \(time)"
    }
}

/// Un vol de l'agenda avec son avis météo, ce que l'île affiche.
public struct FlightBriefing: Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var aerodrome: String
    /// nil tant que la météo n'a pas été lue (ou si le réseau manque).
    public var briefing: FlightWeather.Briefing?
    public var fetchedAt: Date?

    public init(title: String, start: Date, end: Date, aerodrome: String, briefing: FlightWeather.Briefing? = nil, fetchedAt: Date? = nil) {
        self.title = title
        self.start = start
        self.end = end
        self.aerodrome = aerodrome
        self.briefing = briefing
        self.fetchedAt = fetchedAt
    }
}
