import Foundation
import Testing
@testable import IslandCore

@Suite("Météo de vol")
struct FlightWeatherTests {
    typealias FW = FlightWeather

    static let config = FW.Config(aerodrome: "LFPN", metarStations: ["LFPN", "LFPO"], tafStation: "LFPO",
                                  runways: [70, 250], calendars: ["Famille"],
                                  patterns: FW.generalPatterns + ["aerogest", #"\bLFPN\b"#, "toussus"])

    // Réponses réelles de l'API (1er décembre 2026, 22 h 30 Z).
    static let metarJSON = """
    [{"icaoId":"LFPN","obsTime":1796164200,"rawOb":"METAR LFPN 012230Z AUTO 18007KT 8000 OVC005 06/06 Q1027","wdir":180,"wspd":7,"wgst":null,"visib":4.97,"clouds":[{"cover":"OVC","base":500}],"wxString":null},
     {"icaoId":"LFPO","obsTime":1796164200,"rawOb":"METAR LFPO 012230Z 17005KT 9999 FEW010 BKN066 06/06 Q1027 NOSIG","wdir":170,"wspd":5,"wgst":null,"visib":"6+","clouds":[{"cover":"FEW","base":1000},{"cover":"BKN","base":6600}],"wxString":null}]
    """
    static let tafJSON = """
    [{"rawTAF":"TAF LFPO 011700Z 0118/0224 18006KT 9999 OVC008 PROB40 TEMPO 0118/0122 BKN012 BECMG 0122/0124 SCT030 PROB40 TEMPO 0210/0216 BKN012","validTimeFrom":1796148000,"validTimeTo":1796256000,"fcsts":[
     {"timeFrom":1796148000,"timeTo":1796162400,"fcstChange":null,"probability":null,"wdir":180,"wspd":6,"wgst":null,"visib":"6+","clouds":[{"cover":"OVC","base":800,"type":null}],"wxString":null},
     {"timeFrom":1796148000,"timeTo":1796162400,"fcstChange":"TEMPO","probability":40,"wdir":null,"wspd":null,"wgst":null,"visib":"","clouds":[{"cover":"BKN","base":1200,"type":null}],"wxString":null},
     {"timeFrom":1796162400,"timeTo":1796256000,"fcstChange":"BECMG","probability":null,"wdir":180,"wspd":6,"wgst":null,"visib":"6+","clouds":[{"cover":"SCT","base":3000,"type":null}],"wxString":null},
     {"timeFrom":1796205600,"timeTo":1796227200,"fcstChange":"TEMPO","probability":40,"wdir":null,"wspd":null,"wgst":null,"visib":"","clouds":[{"cover":"BKN","base":1200,"type":null}],"wxString":null}]}]
    """

    static func decoded() throws -> ([FW.Metar], FW.Taf) {
        let metars = try JSONDecoder().decode([FW.Metar].self, from: Data(metarJSON.utf8))
        let taf = try JSONDecoder().decode([FW.Taf].self, from: Data(tafJSON.utf8))
        return (metars, taf[0])
    }

    @Test func decodesTheRealAPI() throws {
        let (metars, taf) = try Self.decoded()
        #expect(metars.count == 2)
        #expect(FW.visibilityKm(metars[0].conditions) == 8)
        #expect(FW.visibilityKm(metars[1].conditions) == 9.7)
        #expect(FW.ceiling(metars[0].conditions) == 500)
        #expect(taf.fcsts.count == 4)
        #expect(taf.fcsts[1].kind == "TEMPO")
        #expect(FW.visibilityKm(taf.fcsts[1].conditions) == nil)
    }

    @Test func metarOverLFPNIsBelowTheCeiling() throws {
        let (metars, _) = try Self.decoded()
        #expect(FW.issues(metars[0].conditions, config: Self.config) == ["plafond 500 ft < \(2000.formatted())"])
        #expect(FW.issues(metars[1].conditions, config: Self.config).isEmpty)
    }

    @Test func flightTomorrowMorningIsMarginalBecauseOfTheTempo() throws {
        let (metars, taf) = try Self.decoded()
        // 2 décembre, 11 h → 12 h 30 Z : BECMG dans les minima, PROB40 TEMPO BKN012 dehors.
        let start = Date(timeIntervalSince1970: 1796205600 + 3600)
        let b = FW.evaluate(metars: metars, taf: taf, start: start, end: start.addingTimeInterval(5400), config: Self.config)
        #expect(b.verdict == .marginal)
        #expect(b.summary == "plafond \(1200.formatted()) ft < \(2000.formatted()) (temporaire)")
        #expect(b.metars.map(\.station) == ["LFPN", "LFPO"])
    }

    @Test func flightTonightIsOutsideTheMinima() throws {
        let (metars, taf) = try Self.decoded()
        let start = Date(timeIntervalSince1970: 1796150000)
        let b = FW.evaluate(metars: metars, taf: taf, start: start, end: start.addingTimeInterval(3600), config: Self.config)
        #expect(b.verdict == .bad)
        #expect(b.summary.hasPrefix("plafond 800 ft < \(2000.formatted())"))
    }

    @Test func flightAfterTheTafIsUnknownNeverGreen() throws {
        let (metars, taf) = try Self.decoded()
        let start = Date(timeIntervalSince1970: 1796256000 + 7200)
        let b = FW.evaluate(metars: metars, taf: taf, start: start, end: start.addingTimeInterval(3600), config: Self.config)
        #expect(b.verdict == .unknown)
        #expect(b.summary == "prévision pas encore publiée pour ce vol")
        #expect(FW.evaluate(metars: [], taf: nil, start: start, end: start, config: Self.config).verdict == .unknown)
    }

    @Test func goodWhenEverythingFits() {
        let ok = FW.Conditions(wdir: .number(250), wspd: 8, visib: .text("6+"), clouds: [.init(cover: "SCT", base: 3500)])
        let taf = FW.Taf(rawTAF: nil, validTimeFrom: 0, validTimeTo: 10_000,
                         fcsts: [.init(timeFrom: 0, timeTo: 10_000, conditions: ok)])
        let b = FW.evaluate(metars: [], taf: taf, start: Date(timeIntervalSince1970: 1000),
                            end: Date(timeIntervalSince1970: 5000), config: Self.config)
        #expect(b.verdict == .good)
        // Un trou dans les périodes de base : inconnu.
        let gap = FW.Taf(rawTAF: nil, validTimeFrom: 0, validTimeTo: 10_000,
                         fcsts: [.init(timeFrom: 0, timeTo: 2000, conditions: ok), .init(timeFrom: 3000, timeTo: 10_000, fcstChange: "FM", conditions: ok)])
        #expect(FW.coverage(gap, from: 1000, to: 5000) != nil)
    }

    @Test func crosswindOnRunways07And25() {
        // Vent du nord (0°) de 12 kt : 12 × sin 70° ≈ 11 kt de travers. 0° n'est pas « pas de vent ».
        #expect(FW.crosswind(direction: .number(0), speed: 12, runways: [70, 250]) == 11)
        // Dans l'axe : pas de travers.
        #expect(FW.crosswind(direction: .number(250), speed: 12, runways: [70, 250]) == 0)
        // Variable : tout le vent compte.
        #expect(FW.crosswind(direction: .text("VRB"), speed: 6, runways: [70, 250]) == 6)
        #expect(FW.crosswind(direction: nil, speed: 0, runways: [70, 250]) == 0)
    }

    @Test func forbiddenPhenomena() {
        let storm = FW.Conditions(wdir: .number(250), wspd: 5, visib: .number(6), wxString: "TSRA")
        #expect(FW.issues(storm, config: Self.config) == ["orage"])
        let cb = FW.Conditions(wdir: .number(250), wspd: 5, visib: .number(6), clouds: [.init(cover: "SCT", base: 3000, type: "CB")])
        #expect(FW.issues(cb, config: Self.config) == ["cumulonimbus"])
        let light = FW.Conditions(wdir: .number(250), wspd: 5, visib: .number(6), wxString: "-RA")
        #expect(FW.issues(light, config: Self.config).isEmpty)
    }

    @Test func flightsFromTheAgenda() {
        let c = Self.config
        #expect(FW.isFlight(calendar: "Famille", texts: ["Vol DR400", nil], config: c))
        #expect(FW.isFlight(calendar: "famille", texts: ["Réservation", "Aéroclub de Toussus"], config: c))
        #expect(FW.isFlight(calendar: "Famille", texts: ["Leçon 12 F-GNHK"], config: c))
        #expect(!FW.isFlight(calendar: "Calendrier", texts: ["Vol DR400"], config: c))
        #expect(!FW.isFlight(calendar: "Famille", texts: ["Volley", "Dîner"], config: c))
    }

    @Test func readsThePortalProfile() {
        let json = """
        {"aviation":{"aerodrome":"LFPN","terrains_metar":["LFPN","LFPO"],"terrain_taf":"LFPO","pistes":[70,250],
         "calendriers_vols":["Famille"],"motifs_vol":["aerogest"],"minima":{"vent_max_kt":12}}}
        """
        let c = FW.config(fromPortalProfile: Data(json.utf8))
        #expect(c?.tafStation == "LFPO")
        #expect(c?.runways == [70, 250])
        #expect(c?.minima.maxWind == 12)
        #expect(c?.minima.maxGust == 20)
        #expect(c?.patterns.last == "aerogest")
        #expect(c?.isUsable == true)
        #expect(FW.config(fromPortalProfile: Data("{}".utf8)) == nil)
    }

    @Test func whenTheFlightIs() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Paris")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 20))!
        let at = { (d: Int, h: Int) in cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h))! }
        #expect(FW.whenLabel(start: at(1, 21), end: at(1, 22), now: now, calendar: cal, locale: Locale(identifier: "fr_FR")) == "aujourd'hui 21:00")
        #expect(FW.whenLabel(start: at(2, 11), end: at(2, 12), now: now, calendar: cal, locale: Locale(identifier: "fr_FR")) == "demain 11:00")
        #expect(FW.whenLabel(start: at(3, 9), end: at(3, 10), now: now, calendar: cal, locale: Locale(identifier: "fr_FR")) == "jeu. 09:00")
        #expect(FW.whenLabel(start: at(1, 19), end: at(1, 21), now: now, calendar: cal, locale: Locale(identifier: "fr_FR")) == "en cours")
        // Dans plus d'une semaine : la date en plus du jour.
        #expect(FW.whenLabel(start: at(12, 10), end: at(12, 11), now: now, calendar: cal, locale: Locale(identifier: "fr_FR")) == "sam. 12 déc. 10:00")
    }
}
