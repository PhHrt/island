import AVKit
import IslandCore
import SwiftUI

/// Vue ouverte : lecteur + paroles, puis une ligne d'état (date, météo, Concentration, sortie audio, batterie).
struct ExpandedView: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            if let request = model.pendingPermission {
                PermissionCard(request: request) { decision in
                    model.respondToPermission(request, decision)
                }
            }
            if let np = model.nowPlaying, Prefs.showMusic {
                PlayerView(nowPlaying: np)
                if model.hasSyncedLyrics, let lyrics = model.lyrics {
                    ExpandedLyrics(lyrics: lyrics, nowPlaying: np)
                        .frame(height: Layout.expandedLyrics - 10)
                }
            } else {
                HStack(spacing: 10) {
                    ArtworkView(image: nil, size: 52, corner: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rien en lecture").font(.system(size: 14, weight: .semibold))
                        Text("Lance un morceau ou une vidéo").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
            if let event = model.agendaEvent {
                AgendaEventRow(event: event)
            }
            ForEach(model.agendaTasks) { task in
                AgendaTaskRow(task: task)
            }
            if model.shelfVisible {
                ShelfRow()
            }
            if let item = PortalService.shared.recent, Date().timeIntervalSince(item.date) < 15 * 60 {
                PortalShelf(item: item)
            }
            if model.activityVisible {
                ForEach(model.agentSessions) { session in
                    Button { model.jumpToSession(session) } label: {
                        AgentActivityRow(activity: session.activity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(session.jump.placeLabel.isEmpty ? "Session Claude Code"
                          : "Revenir à la session (\(session.jump.placeLabel))")
                }
            }
            StatusRow()
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
        .foregroundStyle(.primary)
    }
}
