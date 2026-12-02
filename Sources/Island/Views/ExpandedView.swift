import AVKit
import IslandCore
import SwiftUI

/// Vue ouverte : carte d'autorisation éventuelle, blocs dans l'ordre choisi dans les réglages, puis la ligne d'état
/// (date, météo, Concentration, sortie audio, batterie).
struct ExpandedView: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            if let request = model.pendingPermission {
                if request.isPlan {
                    PlanCard(request: request)
                        .id(request.id)
                        .frame(height: model.permissionCardHeight - 8, alignment: .top)
                } else if request.isQuestion {
                    QuestionCard(request: request)
                        .id(request.id)
                        .frame(height: model.permissionCardHeight - 8, alignment: .top)
                } else {
                    PermissionCard(request: request) { decision in
                        model.respondToPermission(request, decision)
                    }
                }
            }
            if model.textEntry == .inbox {
                QuickAddRow()
            }
            if model.cameraPreviewOn {
                CameraPreviewBlock()
            }
            if model.textEntry == .clipboard {
                ClipboardPanel()
            } else {
                ForEach(model.visibleSections) { section in
                    sectionView(section)
                }
            }
            if model.textEntry != .clipboard, model.visibleSections.isEmpty {
                HStack(spacing: 10) {
                    ArtworkView(image: nil, size: 52, corner: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rien en lecture").font(.system(size: 14, weight: .semibold))
                        Text("Lance un morceau ou une vidéo").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
            StatusRow()
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
        .foregroundStyle(.primary)
    }

    @ViewBuilder
    private func sectionView(_ section: ExpandedSection) -> some View {
        switch section {
        case .music:
            if let np = model.nowPlaying {
                PlayerView(nowPlaying: np)
                if model.hasSyncedLyrics, let lyrics = model.lyrics {
                    ExpandedLyrics(lyrics: lyrics, nowPlaying: np)
                        .frame(height: Layout.expandedLyrics - 10)
                }
            }
        case .agenda:
            if let event = model.agendaEvent { AgendaEventRow(event: event) }
        case .flight:
            if let flight = model.flight { FlightWeatherRow(flight: flight) }
        case .reminders:
            ForEach(model.agendaTasks) { AgendaTaskRow(task: $0) }
        case .shelf:
            ShelfRow()
        case .portal:
            if let item = PortalService.shared.recent { PortalShelf(item: item) }
        case .agents:
            ForEach(model.agentSessions) { session in
                Button { model.jumpToSession(session) } label: {
                    AgentActivityRow(activity: session.activity, agent: session.agent)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(session.jump.placeLabel.isEmpty ? String(localized: "Session \(session.agent.productName)")
                      : String(localized: "Revenir à la session (\(session.jump.placeLabel))"))
            }
        case .shortcuts:
            ShortcutsRow()
        case .claudeUsage:
            if let usage = model.claudeUsage { ClaudeUsageRow(usage: usage) }
        case .systemStats:
            SystemStatsRow(stats: model.systemStats)
        }
    }
}
