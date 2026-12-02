import IslandCore
import SwiftUI

/// Prochain vol et avis météo : quand et où, une pastille (dans tes minima, limite, hors minima, inconnu),
/// puis ce qui coince. Le survol montre le TAF et les METAR bruts.
struct FlightWeatherRow: View {
    let flight: FlightBriefing

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Image(systemName: "airplane")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                    Text(String(localized: "Vol \(FlightWeather.whenLabel(start: flight.start, end: flight.end, now: ctx.date))"))
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                    if !flight.aerodrome.isEmpty {
                        Text(flight.aerodrome)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    badge
                }
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 26)
            }
        }
        .help(tooltip)
    }

    private var badge: some View {
        let verdict = flight.briefing?.verdict
        return HStack(spacing: 4) {
            Circle().fill(Self.tint(verdict)).frame(width: 7, height: 7)
            Text(Self.verdictLabel(flight))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Self.tint(verdict))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(Self.tint(verdict).opacity(0.16)))
    }

    private var detail: String { Self.detail(flight) }

    static func detail(_ flight: FlightBriefing) -> String {
        guard let b = flight.briefing else { return String(localized: "METAR et TAF en cours de lecture") }
        var text = b.summary.prefix(1).uppercased() + b.summary.dropFirst()
        // Vol imminent : l'observation du terrain compte autant que la prévision.
        if flight.start.timeIntervalSinceNow < 3 * 3600, let here = b.metars.first(where: { $0.station == flight.aerodrome }),
           !here.issues.isEmpty {
            let now = here.issues.joined(separator: ", ")
            text += " · " + String(localized: "maintenant à \(here.station) : \(now)")
        }
        return text
    }

    private var tooltip: String { Self.tooltip(flight) }

    static func tooltip(_ flight: FlightBriefing) -> String {
        var lines = [flight.title]
        if let b = flight.briefing {
            for m in b.metars where !m.raw.isEmpty { lines.append(m.raw) }
            if let taf = b.rawTAF { lines.append(taf) }
        }
        if let at = flight.fetchedAt { lines.append(String(localized: "Lu \(at.formatted(.relative(presentation: .named))) sur aviationweather.gov")) }
        lines.append(String(localized: "Avis indicatif : la décision revient à l'instructeur."))
        return lines.joined(separator: "\n")
    }

    /// « Dans tes minima »…, « À venir » pour un vol trop lointain pour avoir une prévision, « Lecture… » sinon.
    static func verdictLabel(_ flight: FlightBriefing) -> String {
        guard let b = flight.briefing else { return String(localized: "Lecture…") }
        return b == FlightWeather.notYetForecast ? String(localized: "À venir") : b.verdict.label
    }

    static func tint(_ verdict: FlightWeather.Verdict?) -> Color {
        switch verdict {
        case .good: .green
        case .marginal: .orange
        case .bad: .red
        case .unknown, nil: .gray
        }
    }
}
