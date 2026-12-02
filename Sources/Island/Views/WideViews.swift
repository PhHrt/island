import IslandCore
import SwiftUI

/// Île ouverte en largeur : l'état de part et d'autre de l'encoche, puis une page à la fois (Général en colonnes,
/// Claude, Fichiers, Sessions), et des points pour passer de l'une à l'autre (ou deux doigts sur le trackpad).
struct WideExpandedView: View {
    @Environment(IslandModel.self) private var model

    /// Changement de page : la nouvelle arrive du côté où l'on va, en glissant un peu et en fondu.
    private static let pageSpring = Animation.spring(response: 0.38, dampingFraction: 0.86)

    var body: some View {
        let page = model.currentPage
        let width = model.islandSize.width
        // Chaque côté de l'encoche a une largeur fixe : rien ne peut pousser l'île de travers.
        let wing = max(0, (width - 2 * Layout.wingInset - model.notch.width - 16) / 2)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                StatusDateWeather().frame(width: wing, alignment: .leading)
                Spacer(minLength: 0)
                StatusControls().frame(width: wing, alignment: .trailing)
            }
            .padding(.horizontal, Layout.wingInset - Layout.wideInset)
            .frame(width: width - 2 * Layout.wideInset, height: model.notch.height)

            VStack(spacing: 10) {
                if model.textEntry == .inbox { QuickAddRow() }
                if model.cameraPreviewOn { CameraPreviewBlock() }
                ZStack(alignment: .topLeading) {
                    pageView(page)
                        .id(page)
                        .transition(pageTransition)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                // La page suit les doigts pendant le glisser, et pâlit un peu en s'éloignant.
                .offset(x: model.pageDrag)
                .opacity(1 - min(0.45, abs(model.pageDrag) / 420))
            }
            .padding(.top, Layout.wideTop)
            .frame(width: width - 2 * Layout.wideInset, height: Layout.wideTop + model.widePageHeight, alignment: .top)

            if model.pages.count > 1, model.textEntry != .clipboard {
                PageDots(pages: model.pages, current: page)
                    .frame(height: Layout.pageDots)
            }
        }
        .padding(.horizontal, Layout.wideInset)
        .animation(Self.pageSpring, value: page)
    }

    private var pageTransition: AnyTransition {
        let d: CGFloat = model.pageStep >= 0 ? 1 : -1
        return .asymmetric(insertion: .offset(x: 48 * d).combined(with: .opacity),
                           removal: .offset(x: -48 * d).combined(with: .opacity))
    }

    @ViewBuilder
    private func pageView(_ page: IslandPage) -> some View {
        if model.textEntry == .clipboard {
            ClipboardPanel()
        } else {
            switch page {
            case .general(let i):
                let columns = model.generalColumnPages
                VStack(alignment: .leading, spacing: 10) {
                    if i == 0, model.claudeInline, let request = model.pendingPermission {
                        InlineClaudeCard(request: request)
                            .transition(.opacity.combined(with: .offset(y: -6)))
                    }
                    if columns.indices.contains(i) {
                        GeneralPageView(columns: columns[i])
                    } else if !(i == 0 && model.claudeInline) {
                        NothingPlaying()
                    }
                }
            case .claude:
                if let request = model.pendingPermission {
                    ClaudePageView(request: request)
                }
            case .files:
                VStack(spacing: 10) {
                    if model.shelfVisible { ShelfRow().frame(height: Layout.fileShelf - 10) }
                    if model.portalRecent, let item = PortalService.shared.recent { PortalShelf(item: item) }
                }
            case .agents:
                VStack(spacing: 0) {
                    ForEach(model.agentSessions) { session in
                        Button { model.jumpToSession(session) } label: {
                            AgentActivityRow(activity: session.activity)
                                .frame(height: Layout.agentLine)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(session.jump.placeLabel.isEmpty ? "Session Claude Code"
                              : "Revenir à la session (\(session.jump.placeLabel))")
                    }
                }
            }
        }
    }
}

/// Points sous la page : un par page, celui de la page affichée plus marqué ; Claude en orange quand il attend.
struct PageDots: View {
    @Environment(IslandModel.self) private var model
    let pages: [IslandPage]
    let current: IslandPage

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pages, id: \.self) { page in
                Button { model.showPage(page) } label: {
                    Capsule()
                        .fill(color(page))
                        .frame(width: page == current ? 16 : 6, height: 6)
                        .frame(width: page == current ? 26 : 16, height: Layout.pageDots)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(page.label)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: current)
    }

    private func color(_ page: IslandPage) -> Color {
        if page == .claude { return .orange.opacity(page == current ? 1 : 0.75) }
        return page == current ? .primary.opacity(0.9) : .primary.opacity(0.25)
    }
}

/// Page Général : les colonnes côte à côte, séparées d'un filet.
struct GeneralPageView: View {
    let columns: [GeneralColumn]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(columns.enumerated()), id: \.element) { index, column in
                if index > 0 {
                    Rectangle().fill(.primary.opacity(0.08)).frame(width: 0.5)
                        .padding(.horizontal, IslandPages.columnSpacing / 2)
                }
                GeneralColumnView(column: column)
                    .frame(minWidth: column.width, maxWidth: column == .music ? 380 : column == .sessions ? 340 : 230,
                           alignment: .topLeading)
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

struct GeneralColumnView: View {
    @Environment(IslandModel.self) private var model
    @AppStorage(Prefs.Key.shortcuts) private var shortcutsStored = ""
    let column: GeneralColumn

    var body: some View {
        switch column {
        case .music:
            if let np = model.nowPlaying {
                MusicColumn(nowPlaying: np)
                    // Cadre publié pour le geste : glisser ici change de morceau, ailleurs de page.
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.musicFrame = $0 }
                    .onDisappear { model.musicFrame = .zero }
            }
        case .sessions:
            titled {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.agentSessions.prefix(IslandPages.sessionsInColumn)) { session in
                        Button { model.jumpToSession(session) } label: {
                            AgentActivityRow(activity: session.activity)
                                .frame(height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(session.jump.placeLabel.isEmpty ? "Session Claude Code"
                              : "Revenir à la session (\(session.jump.placeLabel))")
                    }
                }
            }
        case .today:
            titled { TodayColumn() }
        case .reminders:
            titled {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.agendaTasks.prefix(3)) { AgendaTaskRow(task: $0) }
                    if model.agendaTasks.count > 3 {
                        Text("et \(model.agendaTasks.count - 3) autre\(model.agendaTasks.count > 4 ? "s" : "")")
                            .font(.system(size: 11)).foregroundStyle(.tertiary).padding(.leading, 26)
                    }
                }
            }
        case .shortcuts:
            titled {
                VStack(spacing: 5) {
                    ForEach(IslandShortcuts.parse(shortcutsStored).prefix(3), id: \.self) { name in
                        ShortcutButton(name: name, state: model.shortcutStates[name]) { model.runShortcut(name) }
                            .frame(height: 24)
                    }
                }
            }
        case .mac:
            titled { MacColumn() }
        }
    }

    private func titled<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(column.title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.tertiary)
            content()
        }
    }
}

/// Musique en colonne : pochette et titre, barre de lecture, commandes au centre.
struct MusicColumn: View {
    let nowPlaying: NowPlaying

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                ArtworkView(image: nowPlaying.artwork, size: 44, corner: 10)
                    .shadow(color: nowPlaying.accent.opacity(0.35), radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(nowPlaying.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(nowPlaying.artist).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Scrubber(nowPlaying: nowPlaying)
            Controls(isPlaying: nowPlaying.isPlaying)
                .frame(maxWidth: .infinity)
        }
    }
}

/// Réunion en cours ou suivante, et prochain vol.
struct TodayColumn: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(alignment: .leading, spacing: 8) {
                if let event = model.agendaEvent {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                        HStack(spacing: 6) {
                            Text(Agenda.countdown(to: event, now: ctx.date))
                                .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                            if let url = event.meetingURL {
                                Button("Rejoindre") { NSWorkspace.shared.open(url) }
                                    .buttonStyle(.bordered).controlSize(.mini)
                            }
                        }
                    }
                    .help(event.calendar.isEmpty ? event.title : "\(event.title) · \(event.calendar)")
                }
                if Prefs.flightWeather, let flight = model.flight {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: "airplane").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            Text("Vol \(FlightWeather.whenLabel(start: flight.start, end: flight.end, now: ctx.date))")
                                .font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Circle().fill(FlightWeatherRow.tint(flight.briefing?.verdict)).frame(width: 6, height: 6)
                            Text((flight.briefing?.verdict.label ?? "Lecture…") + " · " + FlightWeatherRow.detail(flight))
                                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    .help(FlightWeatherRow.tooltip(flight))
                }
            }
        }
    }
}

/// Processeur, mémoire, réseau et quota Claude, une mesure par ligne.
struct MacColumn: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if Prefs.systemStats {
                let s = model.systemStats
                gauge("cpu", "Processeur", s?.cpu, SystemStatsRow.tint(s?.cpu ?? 0))
                gauge("memorychip", "Mémoire", s?.memory, SystemStatsRow.tint(s?.pressure ?? .normal))
                HStack(spacing: 8) {
                    Image(systemName: "network").foregroundStyle(.secondary).frame(width: 16)
                    Text("↓ \(s.map { SystemStats.rateLabel($0.download) } ?? "–")")
                    Text("↑ \(s.map { SystemStats.rateLabel($0.upload) } ?? "–")")
                }
                .foregroundStyle(.secondary)
            }
            if let usage = model.claudeUsage, let w = usage.fiveHour {
                gauge("gauge.with.dots.needle.50percent", "Quota Claude sur 5 heures", w.percent / 100,
                      ClaudeUsageRow.tint(w.percent), label: "5 h")
            }
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
    }

    private func gauge(_ symbol: String, _ help: String, _ value: Double?, _ tint: Color, label: String? = nil) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 16)
            Capsule().fill(.primary.opacity(0.12))
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Capsule().fill(tint).frame(width: g.size.width * min(1, max(0, value ?? 0)))
                    }
                }
                .frame(height: 4)
            Text(value.map { "\(Int(($0 * 100).rounded())) %" } ?? "–").frame(width: 36, alignment: .trailing)
        }
        .animation(.easeOut(duration: 0.4), value: value)
        .help(label.map { "\(help) (\($0))" } ?? help)
    }
}

/// Page Claude : autorisation, question à choix ou plan, en pleine largeur.
struct ClaudePageView: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest

    var body: some View {
        Group {
            if request.isPlan {
                PlanCard(request: request)
            } else if request.isQuestion {
                QuestionCard(request: request)
            } else {
                PermissionCard(request: request) { decision in model.respondToPermission(request, decision) }
            }
        }
        .id(request.id)
        .frame(height: max(model.permissionCardHeight - 8, Layout.permissionCard), alignment: .top)
    }
}

struct NothingPlaying: View {
    var body: some View {
        HStack(spacing: 10) {
            ArtworkView(image: nil, size: 44, corner: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text("Rien en lecture").font(.system(size: 13.5, weight: .semibold))
                Text("Lance un morceau ou une vidéo").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

/// Demande courte de Claude en haut du Général : autorisation sur une ligne, ou question et ses choix côte à côte.
struct InlineClaudeCard: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest

    var body: some View {
        Group {
            if request.isQuestion, let question = request.questions.first {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        AgentCharacterView(mood: .curious)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(caption(question)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                            Text(question.question).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        countdown
                        Button { model.answerInTerminal(request) } label: { Text("Terminal").foregroundStyle(.secondary) }
                            .buttonStyle(.glass)
                            .help("Répondre dans le terminal de Claude Code")
                    }
                    HStack(spacing: 8) {
                        ForEach(question.options, id: \.label) { option in
                            Button { model.answerQuestions(request, [question.question: option.label]) } label: {
                                VStack(spacing: 0) {
                                    // L'île ne prend jamais le focus : sans couleur explicite, macOS grise le texte.
                                    Text(option.label).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                        .foregroundStyle(.primary)
                                    if !option.description.isEmpty {
                                        Text(option.description).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.glass)
                            .help(option.description)
                        }
                    }
                }
                .frame(height: Layout.inlineQuestion, alignment: .top)
            } else {
                HStack(spacing: 10) {
                    AgentCharacterView(mood: .curious)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Claude Code demande l'autorisation" + (request.project.map { " · \($0)" } ?? ""))
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                        Text(request.summary).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 8)
                    Button { model.respondToPermission(request, .deny) } label: { Text("Refuser").foregroundStyle(.primary) }
                        .buttonStyle(.glass)
                    Button("Autoriser") { model.respondToPermission(request, .allow) }
                        .buttonStyle(.glassProminent)
                        .tint(.green)
                }
                .frame(height: Layout.inlinePermission)
            }
        }
        .controlSize(.regular)
        .id(request.id)
    }

    private var countdown: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            Text("\(request.remaining(at: ctx.date)) s")
                .font(.system(size: 11, design: .rounded)).monospacedDigit().foregroundStyle(.tertiary)
                .help("Ensuite, la question passe dans le terminal")
        }
    }

    private func caption(_ q: AgentQuestion) -> String {
        var parts = ["Claude Code demande"]
        if !q.header.isEmpty { parts.append(q.header) }
        if let project = request.project { parts.append(project) }
        return parts.joined(separator: " · ")
    }
}
