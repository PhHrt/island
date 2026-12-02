import EventKit
import Foundation
import IslandCore

/// Météo du prochain vol : repère le vol dans l'agenda (calendriers et motifs du profil Portal), lit METAR et TAF
/// sur aviationweather.gov et les compare aux minima élève. Rien ne part sur le réseau sans vol dans les 48 heures ;
/// ensuite, une lecture toutes les 30 minutes. Seuls les codes OACI des terrains sont envoyés.
@MainActor
final class FlightWeatherProvider {
    private let model: IslandModel
    private let store = EKEventStore()
    private var timer: Timer?
    private var lastFetch: Date?
    private var lastFlightKey = ""
    private var demoFlight: (title: String, start: Date, end: Date)?
    private var cached: (metars: [FlightWeather.Metar], taf: FlightWeather.Taf?)?
    private let queue = DispatchQueue(label: "io.github.phhrt.phare.flight", qos: .utility)
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.httpAdditionalHeaders = ["User-Agent": "island-mac/1.0"]
        return URLSession(configuration: c)
    }()

    static let refreshInterval: TimeInterval = 30 * 60

    init(model: IslandModel) { self.model = model }

    /// Réglages : ceux du profil Portal (~/.portal/profil.json), sans quoi la fonction reste éteinte.
    static var config: FlightWeather.Config? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".portal/profil.json")
        guard let data = try? Data(contentsOf: url), let c = FlightWeather.config(fromPortalProfile: data), c.isUsable else { return nil }
        return c
    }

    static var configSummary: String {
        guard let c = config else {
            return "Aucun profil aviation trouvé : Phare reprend le terrain, les pistes et les calendriers de vol du profil Portal (~/.portal/profil.json)."
        }
        let m = c.minima
        return "Repris du profil Portal : vols du calendrier \(c.calendars.joined(separator: ", ")), terrain \(c.aerodrome), METAR \(c.metarStations.joined(separator: ", ")), TAF \(c.tafStation), pistes \(c.runways.map { String(format: "%02d", Int($0) / 10) }.joined(separator: "/")). Minima : vent \(Int(m.maxWind)) kt, rafales \(Int(m.maxGust)), travers \(Int(m.maxCrosswind)), visibilité \(Int(m.minVisibilityKm)) km, plafond \(m.minCeilingFt) ft."
    }

    func start() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if !Prefs.flightWeather, self.model.flight != nil { self.model.flight = nil }
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 5 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer?.tolerance = 30
        Task { [weak self] in
            guard let self else { return }
            if EKEventStore.authorizationStatus(for: .event) != .fullAccess, Prefs.flightWeather, Prefs.onboardingDone, Self.config != nil {
                _ = try? await self.store.requestFullAccessToEvents()
            }
            self.refresh()
        }
    }

    func demo(inHours hours: Double) {
        let start = Date().addingTimeInterval(hours * 3600)
        demoFlight = ("Vol (démo)", start, start.addingTimeInterval(3600))
        refresh(force: true)
    }

    func refresh(force: Bool = false) {
        guard Prefs.flightWeather, let config = Self.config else { model.flight = nil; return }
        if let demo = demoFlight {
            apply(title: demo.title, start: demo.start, end: demo.end, config: config, force: force)
            return
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { model.flight = nil; return }
        let store = self.store
        queue.async { [weak self] in
            let now = Date()
            let calendars = store.calendars(for: .event).filter { cal in
                config.calendars.contains { $0.caseInsensitiveCompare(cal.title) == .orderedSame }
            }
            var next: (String, Date, Date)?
            if !calendars.isEmpty {
                let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-12 * 3600),
                                                         end: now.addingTimeInterval(FlightWeather.displayHorizon), calendars: calendars)
                next = store.events(matching: predicate)
                    .filter { !$0.isAllDay && $0.status != .canceled && $0.endDate > now }
                    .filter { FlightWeather.isFlight(calendar: $0.calendar?.title ?? "", texts: [$0.title, $0.location, $0.notes], config: config) }
                    .min { $0.startDate < $1.startDate }
                    .map { ($0.title ?? String(localized: "Vol"), $0.startDate, $0.endDate) }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                if let (title, start, end) = next {
                    self.apply(title: title, start: start, end: end, config: config, force: force)
                } else {
                    self.model.flight = nil
                }
            }
        }
    }

    private func apply(title: String, start: Date, end: Date, config: FlightWeather.Config, force: Bool) {
        let key = "\(title)|\(start.timeIntervalSince1970)|\(end.timeIntervalSince1970)"
        let changed = key != lastFlightKey
        lastFlightKey = key
        var flight = model.flight.flatMap { changed ? nil : $0 }
            ?? FlightBriefing(title: title, start: start, end: end, aerodrome: config.aerodrome)
        // Données déjà lues : on réévalue tout de suite (vol déplacé), la lecture réseau suit si besoin.
        if let cached {
            flight.briefing = FlightWeather.evaluate(metars: cached.metars, taf: cached.taf, start: start, end: end, config: config)
        }
        // Vol lointain : affiché, mais sans météo (pas encore publiée) et sans rien lire sur le réseau.
        if start.timeIntervalSinceNow > FlightWeather.lookahead {
            flight.briefing = FlightWeather.notYetForecast
            if model.flight != flight { model.flight = flight }
            return
        }
        if model.flight != flight { model.flight = flight }
        let stale = lastFetch.map { Date().timeIntervalSince($0) > Self.refreshInterval } ?? true
        guard force || stale || cached == nil else { return }
        fetch(config: config)
    }

    private func fetch(config: FlightWeather.Config) {
        lastFetch = Date()
        Task { [weak self] in
            guard let self else { return }
            do {
                async let m = self.session.data(from: FlightWeather.metarURL(config.metarStations))
                async let t = self.session.data(from: FlightWeather.tafURL(config.tafStation))
                let (metarData, tafData) = try await (m.0, t.0)
                let metars = (try? JSONDecoder().decode([FlightWeather.Metar].self, from: metarData)) ?? []
                let taf = (try? JSONDecoder().decode([FlightWeather.Taf].self, from: tafData))?.first
                self.cached = (metars, taf)
                guard var flight = self.model.flight else { return }
                flight.briefing = FlightWeather.evaluate(metars: metars, taf: taf, start: flight.start, end: flight.end, config: config)
                flight.fetchedAt = Date()
                self.model.flight = flight
                DebugLog.write("vol: \(flight.briefing?.verdict.rawValue ?? "?") — \(flight.briefing?.summary ?? "")")
            } catch {
                // Pas de réseau : on garde le dernier avis et on réessaie dans 5 minutes.
                self.lastFetch = Date().addingTimeInterval(-Self.refreshInterval + 5 * 60)
                DebugLog.write("vol: météo indisponible (\(error.localizedDescription))")
            }
        }
    }
}
