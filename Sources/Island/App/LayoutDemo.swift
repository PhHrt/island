import AppKit
import IslandCore
import SwiftUI

/// Vérification de la mise en page (commandes de debug, jamais dans l'usage normal).
/// `layout-demo:m=1,e=1,f=0,r=3,s=2,q=1,t=0` remplit l'île de contenu fictif :
/// m musique, e réunion, f vol, r rappels (0 à 5), s sessions d'agents (0 à 4), q quota, t titres très longs.
/// `layout-report` écrit dans le journal la taille de l'île, la barre du haut, et pour chaque colonne la
/// hauteur prévue et la hauteur réellement occupée. `layout-demo-end` rend l'état réel.
extension IslandModel {
    func startLayoutDemo(_ spec: String) {
        var v: [String: Int] = [:]
        for pair in spec.split(separator: ",") {
            let kv = pair.split(separator: "=")
            if kv.count == 2, let n = Int(kv[1]) { v[String(kv[0])] = n }
        }
        let long = v["t", default: 0] == 1
        let now = Date()
        var demo = LayoutDemo()
        if v["m", default: 1] == 1 {
            demo.nowPlaying = NowPlaying(
                title: long ? "Un morceau au titre vraiment très long pour voir ce qui se passe" : "Truly",
                artist: long ? "Un artiste avec un nom à rallonge et des invités" : "Cigarettes After Sex",
                album: "", duration: 243, elapsed: 47, timestamp: now, rate: 1, isPlaying: true,
                bundleID: "com.apple.Music", appName: "Musique", artwork: nil, artworkPath: nil, accent: .gray)
        }
        if v["e", default: 0] == 1 {
            demo.agendaEvent = AgendaEvent(id: "demo", title: long ? "Réunion de lancement du projet avec toute l'équipe" : "Point d'équipe",
                                           start: now.addingTimeInterval(25 * 60), end: now.addingTimeInterval(85 * 60),
                                           calendar: "Calendrier")
        }
        if v["f", default: 0] == 1 {
            demo.flight = FlightBriefing(title: "Vol (démo)", start: now.addingTimeInterval(5 * 3600),
                                         end: now.addingTimeInterval(6 * 3600), aerodrome: "LFPN")
        }
        demo.agendaTasks = (0..<v["r", default: 0]).map { i in
            AgendaTask(id: "demo-\(i)", title: long ? "Une tâche au titre très long numéro \(i + 1) à ne pas oublier" : "Tâche \(i + 1)",
                       due: now.addingTimeInterval(Double(i + 1) * 3600), hasTime: i % 2 == 0)
        }
        let tools = [("Read", "/x/App.swift"), ("Bash", "swift test"), ("Edit", "/x/Model.swift"), ("Grep", "TODO")]
        let agents = ["claude", "codex", "gemini", "claude"]
        demo.agentSessions = (0..<v["s", default: 0]).compactMap { i in
            let json: [String: Any] = ["session": "demo-\(i)", "agent": agents[i % 4], "event": i == 1 ? "Stop" : "PreToolUse",
                                       "tool": tools[i % 4].0, "target": long ? "/un/chemin/très/long/vers/un/fichier/avec/un/nom/interminable.swift" : tools[i % 4].1,
                                       "cwd": "/Users/x/projet-\(i)", "at": now.timeIntervalSince1970]
            return (try? JSONSerialization.data(withJSONObject: json)).flatMap(AgentSession.parse)
        }
        if v["q", default: 0] == 1 {
            demo.claudeUsage = ClaudeUsage(fiveHour: .init(percent: 41, resetsAt: now.addingTimeInterval(7200)),
                                           sevenDay: .init(percent: 18, resetsAt: now.addingTimeInterval(86400 * 3)), updatedAt: now)
        }
        // Les mesures précédentes restent : une colonne qui ne change pas de taille ne se remesure pas.
        layoutDemo = demo
        page = .general(0)
        isExpanded = true
        debugHold = true
    }

    func endLayoutDemo() {
        layoutDemo = nil
        measuredColumns = [:]
        debugHold = false
    }

    /// Une ligne de constat : tailles, barre du haut, colonnes ; « ÉCART » quand une colonne déborde.
    func layoutReport(spec: String) -> String {
        let size = islandSize
        let wing = max(0, (size.width - 2 * Layout.wingInset - notch.width - 16) / 2)
        var problems: [String] = []
        if statusLeftWidth > wing + 0.5 { problems.append("barre gauche \(Int(statusLeftWidth)) > \(Int(wing))") }
        if statusRightWidth > wing + 0.5 { problems.append("barre droite \(Int(statusRightWidth)) > \(Int(wing))") }
        var parts: [String] = []
        if case .general(let i) = currentPage, generalColumnPages.indices.contains(i) {
            let slots = generalColumnPages[i]
            let content = slots.reduce(0) { $0 + CGFloat($1.points) }
                + CGFloat(max(slots.count - 1, 0)) * CGFloat(IslandPages.columnSpacing + 0.5) + 2 * Layout.wideInset
            if content > size.width + 0.5 { problems.append("colonnes \(Int(content)) > île \(Int(size.width)) (resserrées)") }
            let pageBody = generalHeight(slots)
            for slot in slots {
                var stackHeight: CGFloat = 0
                for c in slot.columns {
                    let planned = columnHeight(c)
                    let real = measuredColumns[c.kind]
                    stackHeight += real?.height ?? 0
                    let note = real.map { "\(c.kind.rawValue) prévu \(Int(planned)) réel \(Int($0.height.rounded()))×\(Int($0.width.rounded()))" }
                        ?? "\(c.kind.rawValue) prévu \(Int(planned)) non mesuré"
                    parts.append(note)
                    if let real, real.height > planned + 1 { problems.append("ÉCART \(c.kind.rawValue) +\(Int(real.height - planned))") }
                }
                stackHeight += CGFloat(GeneralLayout.stackGap) * CGFloat(slot.columns.count - 1)
                if stackHeight > pageBody + 1 { problems.append("ÉCART pile \(slot.id) \(Int(stackHeight)) > page \(Int(pageBody))") }
            }
            parts.insert("places " + slots.map(\.id).joined(separator: " | ") + " (\(generalColumnPages.count) page(s))", at: 0)
        } else {
            parts.append("page \(currentPage.label)")
        }
        return "layout [\(spec)] île \(Int(size.width))×\(Int(size.height)) (min \(Int(minimumWideWidth)), max \(Int(wideWidth))) "
            + "barre \(Int(statusLeftWidth))/\(Int(statusRightWidth)) côté \(Int(wing)) · " + parts.joined(separator: " · ")
            + (problems.isEmpty ? " · OK" : " · PROBLÈMES : " + problems.joined(separator: ", "))
    }
}
