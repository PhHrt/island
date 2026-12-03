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
                HStack(spacing: 10) {
                    StatusDateWeather()
                    // Crayon : modifier la page Général directement dans l'île.
                    if case .general = page, !model.editingGeneral, model.onboarding == nil {
                        Button { model.editingGeneral = true } label: {
                            Image(systemName: "pencil").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                .frame(width: 20, height: 20).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "Modifier le Général"))
                    }
                    // Micro et caméra à gauche : les deux côtés de l'encoche s'équilibrent, l'île rétrécit.
                    if Prefs.callControls {
                        HStack(spacing: 8) { CallButtons() }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.statusLeftWidth = $0 }
                .frame(width: wing, alignment: .leading)
                Spacer(minLength: 0)
                StatusControls()
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.statusRightWidth = $0 }
                    .frame(width: wing, alignment: .trailing)
            }
            .padding(.horizontal, Layout.wingInset - Layout.wideInset)
            .frame(width: width - 2 * Layout.wideInset, height: model.notch.height)
            // La barre du haut est toujours sur la bande noire de l'encoche, même en thème clair : texte clair.
            .environment(\.colorScheme, .dark)

            if model.editingGeneral {
                GeneralEditor()
                    .padding(.top, Layout.wideTop)
                    .frame(width: width - 2 * Layout.wideInset, height: Layout.wideTop + Layout.generalEditor, alignment: .top)
            } else if model.onboarding != nil {
                OnboardingView()
                    .padding(.top, Layout.wideTop)
                    .frame(width: width - 2 * Layout.wideInset, height: Layout.wideTop + model.onboardingHeight + Layout.pageDots,
                           alignment: .top)
            } else {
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
                        GeneralPageView(slots: columns[i])
                    } else if !(i == 0 && model.claudeInline) {
                        NothingPlaying()
                    }
                }
            case .claude:
                if let request = model.pendingPermission {
                    ClaudePageView(request: request)
                }
            case .files:
                FilesPageView()
            case .agents:
                VStack(spacing: 0) {
                    ForEach(model.agentSessions) { session in
                        Button { model.jumpToSession(session) } label: {
                            AgentActivityRow(activity: session.activity, agent: session.agent)
                                .frame(height: Layout.agentLine)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(session.jump.placeLabel.isEmpty ? String(localized: "Session \(session.agent.productName)")
                              : String(localized: "Revenir à la session (\(session.jump.placeLabel))"))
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
/// Deux colonnes peu remplies peuvent partager une place, l'une sous l'autre (empilement automatique).
struct GeneralPageView: View {
    @Environment(IslandModel.self) private var model
    let slots: [GeneralLayout.Slot]
    /// Chaque colonne garde son identité d'une disposition à l'autre : quand deux colonnes s'empilent ou se
    /// séparent, elles glissent à leur nouvelle place au lieu d'apparaître d'un coup.
    @Namespace private var space

    var body: some View {
        GeometryReader { geo in
            let scale = Self.scale(for: slots, available: geo.size.width)
            HStack(alignment: .top, spacing: 0) {
                // Peu de contenu dans une île à sa largeur minimale : les colonnes se centrent au lieu de laisser
                // un vide à droite.
                Spacer(minLength: 0)
                ForEach(Array(slots.enumerated()), id: \.element.id) { index, slot in
                    if index > 0 {
                        Rectangle().fill(.primary.opacity(0.08)).frame(width: 0.5)
                            .padding(.horizontal, IslandPages.columnSpacing / 2)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(slot.columns.enumerated()), id: \.element.id) { row, column in
                            if row > 0 {
                                Rectangle().fill(.primary.opacity(0.08)).frame(height: 0.5)
                                    .padding(.vertical, (GeneralLayout.stackGap - 0.5) / 2)
                            }
                            GeneralColumnView(column: column)
                                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                                    if model.layoutDemo != nil { model.measuredColumns[column.kind] = size }
                                }
                                .matchedGeometryEffect(id: column.id, in: space)
                        }
                    }
                    .frame(width: slot.points * scale, alignment: .topLeading)
                }
                Spacer(minLength: 0)
            }
            .animation(.spring(duration: 0.45, bounce: 0.12), value: slots.map(\.id))
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Largeurs calculées ici plutôt que laissées à SwiftUI, qui laissait déborder la dernière colonne.
    /// L'île prend la largeur de ses colonnes : elles ne s'étirent pas, et ne se resserrent ensemble que si
    /// la page dépasse la largeur maximale de l'île.
    static func scale(for slots: [GeneralLayout.Slot], available: CGFloat) -> CGFloat {
        let total = slots.reduce(0) { $0 + $1.points }
        guard total > 0 else { return 1 }
        let gaps = CGFloat(max(0, slots.count - 1)) * (IslandPages.columnSpacing + 0.5)
        return min(1, max(0, available - gaps) / total)
    }
}

struct GeneralColumnView: View {
    @Environment(IslandModel.self) private var model
    @AppStorage(Prefs.Key.shortcuts) private var shortcutsStored = ""
    let column: GeneralLayout.Column

    var body: some View {
        switch column.kind {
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
                            AgentActivityRow(activity: session.activity, agent: session.agent, compact: true)
                                .frame(height: 26)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(AgentActivityRow.help(for: session))
                    }
                }
            }
        case .today:
            titled { TodayColumn(column: column) }
        case .reminders:
            titled {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.agendaTasks.prefix(3)) { AgendaTaskRow(task: $0) }
                    if model.agendaTasks.count > 3 {
                        Text(model.agendaTasks.count == 4 ? String(localized: "et 1 autre")
                             : String(localized: "et \(model.agendaTasks.count - 3) autres"))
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
            titled { MacColumn(column: column) }
        }
    }

    private func titled<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(column.kind.title)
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
    let column: GeneralLayout.Column

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(alignment: .leading, spacing: 8) {
                if column.shows(.meeting), let event = model.agendaEvent {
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
                if column.shows(.flight), Prefs.flightWeather, let flight = model.flight {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: "airplane").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            Text(String(localized: "Vol \(FlightWeather.whenLabel(start: flight.start, end: flight.end, now: ctx.date))"))
                                .font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Circle().fill(FlightWeatherRow.tint(flight.briefing?.verdict)).frame(width: 6, height: 6)
                            Text(FlightWeatherRow.verdictLabel(flight) + " · " + FlightWeatherRow.detail(flight))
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
    let column: GeneralLayout.Column

    var body: some View {
        // Petites jauges rondes l'une sous l'autre, chacune avec sa légende à côté : la colonne reste étroite
        // et occupe la hauteur de la page. Le réseau dit sa qualité en un mot.
        VStack(alignment: .leading, spacing: 4) {
            if Prefs.systemStats {
                let s = model.systemStats
                if column.shows(.cpu) {
                    ring(String(localized: "CPU"), String(localized: "Processeur"), s?.cpu, SystemStatsRow.tint(s?.cpu ?? 0))
                }
                if column.shows(.memory) {
                    ring(String(localized: "RAM"), String(localized: "Mémoire"), s?.memory, SystemStatsRow.tint(s?.pressure ?? .normal))
                }
            }
            if column.shows(.quota), let usage = model.claudeUsage, let w = usage.fiveHour {
                ring("5 h", String(localized: "Quota Claude sur 5 heures"), w.percent / 100, ClaudeUsageRow.tint(w.percent))
            }
            if Prefs.systemStats, column.shows(.network) {
                network(model.systemStats?.network)
            }
        }
        .monospacedDigit()
    }

    private func item<Top: View>(_ caption: String, @ViewBuilder top: () -> Top) -> some View {
        HStack(spacing: 6) {
            top().frame(width: 22, height: 22)
            Text(caption)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func ring(_ caption: String, _ help: String, _ value: Double?, _ tint: Color) -> some View {
        item(caption) {
            ZStack {
                Circle().stroke(.primary.opacity(0.12), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: min(1, max(0, value ?? 0)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value.map { "\(Int(($0 * 100).rounded()))" } ?? "–")
                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
            }
            .animation(.easeOut(duration: 0.4), value: value)
        }
        .help(value.map { String(localized: "\(help) : \(Int(($0 * 100).rounded())) %") } ?? help)
    }

    private func network(_ quality: NetworkQuality?) -> some View {
        let q = quality ?? .good
        return item(q.label) {
            ZStack {
                Circle().fill(.primary.opacity(0.08))
                switch q {
                case .wired: Image(systemName: "cable.connector").font(.system(size: 10, weight: .semibold))
                case .offline: Image(systemName: "wifi.slash").font(.system(size: 10, weight: .semibold)).foregroundStyle(.red)
                default:
                    Image(systemName: "wifi", variableValue: Double(q.bars) / 3)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(q == .poor ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                }
            }
        }
        .help(String(localized: "Réseau : \(q.label)"))
    }

}

/// Page Claude : autorisation, question à choix ou plan, en pleine largeur.
struct ClaudePageView: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest

    var body: some View {
        Group {
            if request.isPlan {
                WidePlanView(request: request)
            } else if request.isQuestion {
                QuestionCard(request: request)
            } else {
                PermissionCard(request: request) { decision in model.respondToPermission(request, decision) }
            }
        }
        .id(request.id)
        .frame(height: request.isPlan ? Layout.widePlan : max(model.permissionCardHeight - 8, Layout.permissionCard),
               alignment: .top)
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
                        HStack(spacing: 5) {
                            AgentDot(kind: request.agent, size: 6)
                            Text((request.isNotice ? String(localized: "\(request.agent.name) attend ton accord")
                                                   : String(localized: "\(request.agent.productName) demande l'autorisation"))
                                 + (request.project.map { " · \($0)" } ?? ""))
                        }
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                        Text(request.summary).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 8)
                    if request.isNotice {
                        // Gemini ne laisse pas répondre d'ici : on y retourne.
                        Button { model.dismissNotice(request) } label: { Text("Ignorer").foregroundStyle(.primary) }
                            .buttonStyle(.glass)
                        Button("Ouvrir le terminal") { model.openNotice(request) }
                            .buttonStyle(TintedGlassButtonStyle(tint: request.agent.tint))
                    } else {
                        Button { model.respondToPermission(request, .deny) } label: { Text("Refuser").foregroundStyle(.primary) }
                            .buttonStyle(.glass)
                        Button("Autoriser") { model.respondToPermission(request, .allow) }
                            .buttonStyle(TintedGlassButtonStyle(tint: .green))
                    }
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
        var parts = [String(localized: "\(request.agent.productName) demande")]
        if !q.header.isEmpty { parts.append(q.header) }
        if let project = request.project { parts.append(project) }
        return parts.joined(separator: " · ")
    }
}

/// Page Fichiers : l'étagère en grandes vignettes, ce qui vient d'arriver de l'iPhone, et les actions en verre.
struct FilesPageView: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 7) {
                Text(model.shelfItems.isEmpty ? String(localized: "Étagère") : (model.shelfItems.count == 1 ? String(localized: "Étagère · 1 fichier")
                    : String(localized: "Étagère · \(model.shelfItems.count) fichiers")))
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.tertiary)
                Group {
                    if model.shelfItems.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "tray.and.arrow.down").foregroundStyle(.cyan)
                            Text("Dépose tes fichiers ici").font(.system(size: 12.5, weight: .medium))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(model.shelfItems) { ShelfTile(item: $0, size: 52) }
                            }
                            .padding(.horizontal, 6)
                        }
                    }
                }
                .frame(height: 80)
                .frame(maxWidth: .infinity)
                .background(.primary.opacity(model.shelfTargeted ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(.cyan.opacity(model.shelfTargeted ? 0.9 : 0))
                )
                .animation(.easeOut(duration: 0.15), value: model.shelfTargeted)
            }
            if model.portalRecent, let item = PortalService.shared.recent {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Reçu de l'iPhone").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.tertiary)
                    PortalReceivedTile(item: item)
                }
                .frame(width: 190)
            }
            if !model.shelfItems.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Envoyer").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.tertiary)
                    action("AirDrop", "dot.radiowaves.up.forward") { model.airDropShelf() }
                    if Prefs.portal {
                        action("iPhone", "iphone.and.arrow.forward") { model.sendShelfToPhone() }
                            .help("Envoyer à l'iPhone avec Portal (récupéré à l'ouverture de l'app)")
                    }
                    action(String(localized: "Vider"), "xmark") { model.clearShelf() }
                        .help("Vider l'étagère (les fichiers ne sont pas supprimés)")
                }
                .frame(width: 120)
            }
        }
    }

    private func action(_ title: String, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label { Text(title).foregroundStyle(.primary) } icon: { Image(systemName: symbol) }
                .font(.system(size: 12, weight: .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.glass)
        .controlSize(.small)
    }
}

/// Dernier fichier reçu de l'iPhone : aperçu, nom, glisser pour le déplacer, bouton Finder.
struct PortalReceivedTile: View {
    let item: PortalItem

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let t = item.thumbnail {
                    Image(nsImage: t).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: PortalService.symbol(for: item)).font(.system(size: 20))
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(2)
                if let url = item.url {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                        Text("Finder").foregroundStyle(.primary)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.mini)
                }
            }
        }
        .frame(height: 80, alignment: .center)
        .onDrag {
            if let url = item.url { return NSItemProvider(contentsOf: url) ?? NSItemProvider() }
            return NSItemProvider()
        }
        .help("Reçu via Portal · glisser pour déplacer")
    }
}

/// Plan de Claude Code en pleine largeur : à gauche le titre et les décisions, à droite le plan à lire.
struct WidePlanView: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest
    @State private var revising = false
    @State private var feedback = ""
    @FocusState private var feedbackFocused: Bool

    private var plan: String { request.plan ?? "" }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    AgentCharacterView(mood: .curious)
                    Text([String(localized: "Plan de Claude Code"), request.project].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(PlanMarkdown.title(plan))
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if revising {
                    TextField("Que faut-il changer ? (facultatif)", text: $feedback, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .lineLimit(2...3)
                        .focused($feedbackFocused)
                        .onSubmit(sendRevision)
                        .onExitCommand { revising = false; model.endTextEntry() }
                        .padding(8)
                        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    button(String(localized: "Envoyer la remarque"), prominent: true, tint: .orange, run: sendRevision)
                } else {
                    button(String(localized: "Accepter le plan"), prominent: true, tint: .green) { model.approvePlan(request) }
                    button("Continuer à planifier", prominent: false) {
                        revising = true
                        model.beginTextEntry(.planFeedback)
                        DispatchQueue.main.async { feedbackFocused = true }
                    }
                }
                HStack(spacing: 8) {
                    Button { model.answerInTerminal(request) } label: { Text("Terminal").foregroundStyle(.secondary) }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .help("Répondre dans Claude Code")
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text("\(request.remaining(at: ctx.date)) s")
                            .font(.system(size: 11, design: .rounded)).monospacedDigit().foregroundStyle(.tertiary)
                            .help("Ensuite, Claude Code demande lui-même")
                    }
                }
            }
            .frame(width: 220)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(PlanMarkdown.blocks(plan).enumerated()), id: \.offset) { _, block in
                        PlanBlockView(block: block)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func button(_ title: String, prominent: Bool, tint: Color? = nil, run: @escaping () -> Void) -> some View {
        Group {
            if prominent {
                Button(action: run) { Text(title).frame(maxWidth: .infinity) }
                    .buttonStyle(TintedGlassButtonStyle(tint: tint ?? .accentColor))
            } else {
                Button(action: run) { Text(title).foregroundStyle(.primary).frame(maxWidth: .infinity) }
                    .buttonStyle(.glass)
            }
        }
        .controlSize(.regular)
    }

    private func sendRevision() {
        model.revisePlan(request, feedback.trimmingCharacters(in: .whitespacesAndNewlines))
        model.endTextEntry()
    }
}

/// Bouton de verre teinté (Autoriser, Accepter) dessiné à la main : l'île ne prend jamais le focus, et macOS
/// éteint alors la teinte des boutons « prominent » standard.
struct TintedGlassButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 28)
            .glassEffect(.regular.tint(tint.opacity(configuration.isPressed ? 0.55 : 0.75)).interactive(), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}
