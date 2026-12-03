import AppKit
import IslandCore
import Observation
import SwiftUI

/// Ce que l'île affiche : un seul état partagé, observé par les vues SwiftUI.
/// Les providers écrivent dedans (toujours sur le main thread), le coordinateur gère les toasts.
@MainActor
@Observable
final class IslandModel {
    enum Mode: Equatable { case idle, compact, expanded, prompter }

    // Géométrie de l'encoche de l'écran courant.
    var notch = NotchMetrics.fallback

    // Interaction
    var isExpanded = false {
        // L'aperçu caméra ne survit jamais à la fermeture de l'île.
        didSet {
            if !isExpanded {
                cameraPreviewOn = false
                textEntry = nil
                page = .general(0)
            }
        }
    }
    var isHovering = false
    /// Ouvre la fenêtre des réglages (action SwiftUI, branchée par la vue de l'île).
    @ObservationIgnored var openSettingsWindow: () -> Void = {}
    /// Commande de debug `hold` : l'île reste ouverte même si la souris s'en va (captures d'écran).
    @ObservationIgnored var debugHold = false

    /// Commande de debug `layout-demo:…` : contenu fictif pour vérifier la mise en page dans toutes les
    /// configurations. Pendant la démo, l'île lit ce contenu ; les providers continuent de mettre à jour l'état
    /// réel, qui revient dès la fin de la démo.
    struct LayoutDemo {
        var nowPlaying: NowPlaying?
        var agentSessions: [AgentSession] = []
        var agendaEvent: AgendaEvent?
        var agendaTasks: [AgendaTask] = []
        var claudeUsage: ClaudeUsage?
        var flight: FlightBriefing?
    }
    var layoutDemo: LayoutDemo?
    /// Taille réelle de chaque colonne du Général, mesurée pendant une démo (comparée à la hauteur prévue).
    @ObservationIgnored var measuredColumns: [GeneralColumn: CGSize] = [:]

    // Données des providers
    var nowPlaying: NowPlaying? {
        get { if let layoutDemo { return layoutDemo.nowPlaying }; return realNowPlaying }
        set { realNowPlaying = newValue }
    }
    var realNowPlaying: NowPlaying?
    var battery: BatteryState?
    var lyrics: Lyrics?
    var weather: WeatherReport?
    var isFocusActive = false
    var isLocked = false
    var lockHeadphoneBattery: HeadphoneBattery?
    var audio = AudioOutputState()

    // Activité de Claude Code (hooks), affichée en vue ouverte tant qu'elle est récente.
    // Sessions Claude Code récentes (une ligne chacune), décisions attendues d'abord.
    var agentSessions: [AgentSession] {
        get { if let layoutDemo { return layoutDemo.agentSessions }; return realAgentSessions }
        set { realAgentSessions = newValue }
    }
    var realAgentSessions: [AgentSession] = []
    @ObservationIgnored var jumpToSession: (AgentSession) -> Void = { _ in }

    var activityVisible: Bool { Prefs.agentActivity && !agentSessions.isEmpty }

    // Agenda et Rappels (EventKit) : réunion en cours ou suivante, rappels du jour.
    var agendaEvent: AgendaEvent? {
        get { if let layoutDemo { return layoutDemo.agendaEvent }; return realAgendaEvent }
        set { realAgendaEvent = newValue }
    }
    var realAgendaEvent: AgendaEvent?
    var agendaTasks: [AgendaTask] {
        get { if let layoutDemo { return layoutDemo.agendaTasks }; return realAgendaTasks }
        set { realAgendaTasks = newValue }
    }
    var realAgendaTasks: [AgendaTask] = []
    var calendarAccess: AgendaProvider.Access = .unknown
    var remindersAccess: AgendaProvider.Access = .unknown
    @ObservationIgnored var completeTask: (AgendaTask) -> Void = { _ in }

    // Étagère : fichiers déposés sur l'île (chemins, pas de copies).
    var shelfItems: [ShelfItem] = []
    /// Vrai pendant qu'un fichier est glissé au-dessus de l'île : elle s'ouvre et montre la zone de dépôt.
    var shelfTargeted = false {
        didSet { if shelfTargeted, !oldValue, Prefs.wideLayout { page = .files } }
    }
    @ObservationIgnored var addToShelf: ([URL]) -> Void = { _ in }
    @ObservationIgnored var removeFromShelf: (ShelfItem) -> Void = { _ in }
    @ObservationIgnored var clearShelf: () -> Void = {}
    @ObservationIgnored var airDropShelf: () -> Void = {}
    @ObservationIgnored var sendShelfToPhone: () -> Void = {}

    var shelfVisible: Bool { Prefs.shelf && (!shelfItems.isEmpty || shelfTargeted) }

    // Micro et caméra (visio).
    var callDevices = CallDevices()
    var cameraPreviewOn = false
    @ObservationIgnored var toggleMicMute: () -> Void = {}

    // Quota de l'abonnement Claude (5 heures, 7 jours), relayé par la ligne d'état de Claude Code.
    var claudeUsage: ClaudeUsage? {
        get { if let layoutDemo { return layoutDemo.claudeUsage }; return realClaudeUsage }
        set { realClaudeUsage = newValue }
    }
    var realClaudeUsage: ClaudeUsage?

    // Raccourcis Apple lancés depuis l'île (état par nom, le temps de l'exécution).
    var shortcutStates: [String: ShortcutRunState] = [:]
    @ObservationIgnored var runShortcut: (String) -> Void = { _ in }

    // Prompteur : le texte défile juste sous la caméra, l'île reste ouverte jusqu'à ce qu'on l'arrête.
    var prompterOn = false
    var prompter = PrompterClock()
    /// Hauteur de défilement possible, mesurée par la vue du texte.
    var prompterMaxOffset: Double = 0

    func startPrompter() {
        prompter = PrompterClock(speed: Prefs.prompterSpeed)
        // Deux secondes pour regarder la caméra avant que le texte ne bouge.
        prompter.play(at: Date(), after: 2)
        isExpanded = false
        prompterOn = true
        DebugLog.write("prompteur: démarré")
    }

    func stopPrompter() {
        prompterOn = false
        isExpanded = false
        DebugLog.write("prompteur: arrêté")
    }

    func togglePrompterPause() { prompter.toggle(at: Date(), maxOffset: prompterMaxOffset) }

    func changePrompterSpeed(by steps: Double) {
        prompter.setSpeed(prompter.speed + steps * PrompterClock.speedStep, at: Date(), maxOffset: prompterMaxOffset)
        Prefs.prompterSpeed = prompter.speed
    }

    func nudgePrompter(by delta: Double) { prompter.nudge(by: delta, at: Date(), maxOffset: prompterMaxOffset) }

    // Demande d'autorisation d'un agent IA en attente de réponse (carte en haut de la vue ouverte).
    var pendingPermission: PermissionRequest? {
        // Claude attend une réponse : l'île s'ouvre sur sa page.
        didSet {
            if pendingPermission != nil, oldValue == nil, Prefs.wideLayout { page = claudeInline ? .general(0) : .claude }
        }
    }
    @ObservationIgnored var respondToPermission: (PermissionRequest, PermissionDecision) -> Void = { _, _ in }
    /// Réponses aux questions à choix (par texte de question), ou « répondre dans le terminal ».
    @ObservationIgnored var answerQuestions: (PermissionRequest, [String: String]) -> Void = { _, _ in }
    @ObservationIgnored var answerInTerminal: (PermissionRequest) -> Void = { _ in }
    /// Alerte d'un agent qui ne laisse pas répondre (Gemini) : l'écarter, ou revenir à sa session.
    @ObservationIgnored var dismissNotice: (PermissionRequest) -> Void = { _ in }
    func openNotice(_ request: PermissionRequest) {
        if let session = agentSessions.first(where: { $0.id == request.session }) { jumpToSession(session) }
        dismissNotice(request)
    }
    /// Plan de Claude Code : accepté, ou à revoir avec une remarque.
    @ObservationIgnored var approvePlan: (PermissionRequest) -> Void = { _ in }
    @ObservationIgnored var revisePlan: (PermissionRequest, String) -> Void = { _, _ in }

    /// Hauteur de la carte en haut de l'île ouverte : autorisation, ou question et ses choix.
    var permissionCardHeight: CGFloat {
        guard let request = pendingPermission else { return 0 }
        if request.isPlan { return Layout.planCard + (textEntry == .planFeedback ? Layout.planFeedback : 0) }
        guard let question = request.questions.first else { return Layout.permissionCard }
        let most = request.questions.map(\.options.count).max() ?? question.options.count
        return Layout.questionHeader + CGFloat(most) * Layout.questionOption + Layout.questionFooter
    }

    // Processeur, mémoire, réseau (mesurés seulement pendant que l'île est ouverte).
    var systemStats: SystemStats?

    // Prochain vol de l'agenda et son avis météo (METAR/TAF contre les minima élève).
    var flight: FlightBriefing? {
        get { if let layoutDemo { return layoutDemo.flight }; return realFlight }
        set { realFlight = newValue }
    }
    var realFlight: FlightBriefing?

    // Saisie au clavier dans l'île (l'île accepte le clavier seulement pendant ce temps).
    enum TextEntry: Equatable { case inbox, clipboard, planFeedback }
    var textEntry: TextEntry?
    @ObservationIgnored var addInboxTask: (QuickTask) -> Bool = { _ in false }
    @ObservationIgnored var reminderListNames: () -> [String] = { [] }

    // Historique du presse-papiers (en mémoire seulement).
    var clipboardItems: [ClipboardHistory.Item] = []
    @ObservationIgnored var clipboardThumbnails: [UUID: NSImage] = [:]
    @ObservationIgnored var copyClipboardItem: (ClipboardHistory.Item) -> Void = { _ in }
    @ObservationIgnored var removeClipboardItem: (ClipboardHistory.Item) -> Void = { _ in }
    @ObservationIgnored var clearClipboardHistory: () -> Void = {}
    @ObservationIgnored var sendClipboardItemToPhone: (ClipboardHistory.Item) -> Void = { _ in }

    func beginTextEntry(_ entry: TextEntry) {
        isExpanded = true
        textEntry = entry
    }

    func endTextEntry() {
        textEntry = nil
    }

    // Mac gardé éveillé : à la main (avec ou sans fin) ou pendant qu'une session Claude Code travaille.
    var keepAwakeLevel: KeepAwake.Level = .off
    var keepAwakeManual = false
    var keepAwakeUntil: Date?
    @ObservationIgnored var setKeepAwake: (TimeInterval?) -> Void = { _ in }
    @ObservationIgnored var stopKeepAwake: () -> Void = {}

    /// Jusqu'à quand la luminosité est pilotée par les touches (la relecture périodique ne doit pas montrer les
    /// niveaux intermédiaires du glissement).
    @ObservationIgnored var brightnessDrivenUntil = Date.distantPast

    // Volume ou luminosité qui vient de changer, affiché sous l'encoche un court instant.
    private(set) var levelHUD: LevelHUD?
    @ObservationIgnored private var levelTask: Task<Void, Never>?

    func showLevel(_ hud: LevelHUD) {
        levelHUD = hud
        levelTask?.cancel()
        levelTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(LevelHUD.duration))
            guard !Task.isCancelled else { return }
            self?.levelHUD = nil
        }
    }

    // Toast affiché en ce moment (géré par post(_:)).
    private(set) var toast: Toast?
    @ObservationIgnored private var toastQueue: [Toast] = []
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    /// Envoie une commande au lecteur (branché par le provider Now Playing).
    @ObservationIgnored var sendCommand: (NowPlayingCommand) -> Void = { _ in }
    @ObservationIgnored var seek: (Double) -> Void = { _ in }
    @ObservationIgnored var selectOutput: (AudioDevice) -> Void = { _ in }

    /// Popup ouverte au-dessus de l'île (menu de sortie, fenêtre AirPlay) : l'île reste alors déployée.
    private var popupsOpen = 0
    private var popupStartedAt: Date?
    private var popupEndedAt: Date?
    /// Bouton AirPlay affiché dans l'île : un clic dessus ne doit pas ouvrir ou fermer l'île.
    @ObservationIgnored weak var airPlayButton: NSView?

    func beginPopup() {
        popupsOpen += 1
        popupStartedAt = Date()
        DebugLog.write("popup: début (\(popupsOpen))")
    }

    func endPopup() {
        popupsOpen = max(0, popupsOpen - 1)
        popupEndedAt = Date()
        DebugLog.write("popup: fin (\(popupsOpen))")
    }

    /// Vrai si un clic sur l'île doit être ignoré : il tombe sur le bouton AirPlay (le geste de l'île le voit
    /// avant que la popup ne s'ouvre), une popup est ouverte, ou elle vient de se fermer.
    var ignoresIslandTap: Bool {
        if let b = airPlayButton, let w = b.window {
            let rect = w.convertToScreen(b.convert(b.bounds, to: nil)).insetBy(dx: -6, dy: -6)
            if rect.contains(NSEvent.mouseLocation) { return true }
        }
        let recentlyClosed = popupEndedAt.map { Date().timeIntervalSince($0) < 0.8 } ?? false
        return isPopupOpen || recentlyClosed
    }

    /// Vrai tant qu'une popup est ouverte. Une popup restée « ouverte » plus de 2 minutes est ignorée,
    /// pour qu'une fin manquée ne bloque jamais l'île.
    var isPopupOpen: Bool {
        guard popupsOpen > 0, let start = popupStartedAt else { return false }
        return Date().timeIntervalSince(start) < 120
    }

    var mode: Mode {
        if onboarding != nil || editingGeneral || pendingPermission != nil || shelfTargeted { return .expanded }
        if prompterOn { return .prompter }
        if isExpanded { return .expanded }
        if toast != nil || levelHUD != nil { return .compact }
        if Prefs.callControls, callDevices.showsMutedInCompact { return .compact }
        if Prefs.showMusic, nowPlaying?.isPlaying == true { return .compact }
        return .idle
    }

    /// Sans encoche (écran externe, MacBook fermé), l'île disparaît au repos : elle ne revient qu'au survol
    /// du haut de l'écran ou quand il y a quelque chose à montrer, sauf si l'utilisateur veut la garder.
    var hidesWhenIdle: Bool { !notch.hasNotch && !Prefs.notchlessPillVisible }

    /// Paroles synchronisées disponibles pour le morceau en cours.
    var hasSyncedLyrics: Bool {
        Prefs.lyrics && Prefs.showMusic && nowPlaying != nil && lyrics?.isSynced == true
    }

    /// Ligne de paroles affichée sous l'encoche en mode compact.
    var showsCompactLyrics: Bool {
        toast == nil && Prefs.lyricsInCompact && hasSyncedLyrics && nowPlaying?.isPlaying == true
    }

    /// Taille de la forme noire (sans les « ailettes » du haut) pour le mode courant.
    var islandSize: CGSize {
        let n = notch
        switch mode {
        case .idle:
            return CGSize(width: n.width, height: n.height)
        case .compact:
            if toast == nil, levelHUD != nil {
                return CGSize(width: n.width + 2 * Layout.compactWing, height: n.height + Layout.levelBar)
            }
            let lyricsWidth = showsCompactLyrics ? Layout.compactLyricsWidth : 0
            return CGSize(width: max(n.width + 2 * Layout.compactWing, lyricsWidth),
                          height: n.height + (showsCompactLyrics ? Layout.lyricLine : 0))
        case .expanded where editingGeneral:
            return CGSize(width: max(n.width + 2 * Layout.compactWing, wideWidth),
                          height: n.height + Layout.wideTop + Layout.generalEditor + Layout.wideBottom)
        case .expanded where onboarding != nil:
            return CGSize(width: max(n.width + 2 * Layout.compactWing, wideWidth),
                          height: n.height + Layout.wideTop + onboardingHeight + Layout.pageDots + Layout.wideBottom)
        case .expanded where Prefs.wideLayout:
            let dots: CGFloat = pages.count > 1 && textEntry != .clipboard ? Layout.pageDots : 0
            return CGSize(width: max(n.width + 2 * Layout.compactWing, expandedWidth),
                          height: n.height + Layout.wideTop + widePageHeight + dots + Layout.wideBottom)
        case .expanded where textEntry == .clipboard:
            // L'historique remplace les blocs le temps de la recherche.
            return CGSize(width: max(n.width + 2 * Layout.compactWing, Layout.expandedWidth),
                          height: n.height + Layout.expandedBase + Layout.clipboardPanel + permissionCardHeight)
        case .expanded:
            let blocks = visibleSections.reduce(CGFloat(0)) { $0 + sectionHeight($1) }
            return CGSize(width: max(n.width + 2 * Layout.compactWing, Layout.expandedWidth),
                          height: n.height + Layout.expandedBase + blocks
                              + (visibleSections.isEmpty ? Layout.musicPlaceholder : 0)
                              + permissionCardHeight
                              + (textEntry == .inbox ? Layout.quickAddRow : 0)
                              + (cameraPreviewOn ? Layout.cameraPreview : 0))
        case .prompter:
            return CGSize(width: max(n.width + 2 * Layout.compactWing, Layout.prompterWidth),
                          height: n.height + Layout.prompterHeight)
        }
    }

    // MARK: Île large en pages

    /// Largeur de l'écran de l'île (pour la largeur de la vue ouverte).
    var screenWidth: CGFloat = 1512
    /// Page choisie ; `pageStep` donne le sens de l'animation (+1 : la nouvelle page arrive de la droite).
    var page: IslandPage = .general(0)

    /// Accueil du premier lancement, affiché dans l'île tant qu'il est en cours.
    var onboarding: OnboardingState?
    var pageStep = 1
    /// Décalage de la page pendant qu'on la fait glisser à deux doigts (0 au repos).
    var pageDrag: CGFloat = 0
    /// Cadre de la colonne de musique dans la fenêtre (origine en haut à gauche) : y glisser change de morceau.
    @ObservationIgnored var musicFrame: CGRect = .zero

    /// Demande de Claude assez courte pour tenir en haut du Général (autorisation, question simple à 4 choix
    /// au plus) ; un plan ou une question longue a sa propre page.
    var claudeInline: Bool {
        guard let r = pendingPermission, !r.isPlan else { return false }
        guard r.isQuestion else { return true }
        return r.questions.count == 1 && !r.questions[0].multiSelect && r.questions[0].options.count <= 4
    }

    var claudeBannerHeight: CGFloat {
        guard claudeInline, let r = pendingPermission else { return 0 }
        return (r.isQuestion ? Layout.inlineQuestion : Layout.inlinePermission) + 10
    }

    /// Largeur maximale de l'île ouverte (selon l'écran).
    var wideWidth: CGFloat { CGFloat(IslandPages.width(forScreenWidth: Double(screenWidth))) }

    /// Largeurs naturelles des deux côtés de la barre du haut (date et météo ; boutons et batterie), mesurées.
    var statusLeftWidth: CGFloat = 0
    var statusRightWidth: CGFloat = 0

    /// Largeur minimale : la barre du haut doit tenir (les deux côtés de l'encoche ont la même largeur, celle du
    /// plus rempli), et jamais moins de 500 points pour garder une silhouette stable (choix de Paul).
    var minimumWideWidth: CGFloat {
        let wing = max(statusLeftWidth, statusRightWidth)
        return max(500, 2 * wing + notch.width + 16 + 2 * Layout.wingInset)
    }

    /// Largeur de l'île ouverte : celle de la page Général affichée (ses colonnes, sans les étirer), entre le
    /// minimum et le maximum. Les autres pages, la saisie et les cartes gardent la largeur maximale.
    var expandedWidth: CGFloat {
        guard case .general(let i) = currentPage, textEntry == nil, !cameraPreviewOn,
              !(i == 0 && claudeInline && pendingPermission != nil) else { return wideWidth }
        let slots = generalColumnPages
        guard slots.indices.contains(i) else { return max(minimumWideWidth, min(wideWidth, minimumWideWidth)) }
        let content = slots[i].reduce(0) { $0 + CGFloat($1.points) }
            + CGFloat(max(slots[i].count - 1, 0)) * CGFloat(IslandPages.columnSpacing + 0.5)
        return min(wideWidth, max(minimumWideWidth, content + 2 * Layout.wideInset))
    }

    /// Disposition du Général choisie par l'utilisateur (colonnes, contenu, largeur, page).
    var generalLayout: GeneralLayout = Prefs.generalLayout {
        didSet { if generalLayout != oldValue { Prefs.generalLayout = generalLayout } }
    }
    /// Mode édition du Général (crayon) : l'île reste ouverte et montre l'éditeur.
    var editingGeneral = false {
        didSet { if editingGeneral { isExpanded = true } }
    }

    /// Une colonne a-t-elle quelque chose à montrer en ce moment ?
    func isColumnShown(_ c: GeneralLayout.Column) -> Bool {
        switch c.kind {
        case .music: Prefs.showMusic && nowPlaying != nil
        case .today: (c.shows(.meeting) && agendaEvent != nil) || (c.shows(.flight) && Prefs.flightWeather && flight != nil)
        case .reminders: !agendaTasks.isEmpty
        case .shortcuts: Prefs.shortcutsInIsland && !Prefs.shortcuts.isEmpty
        case .mac:
            (Prefs.systemStats && !c.contents.isDisjoint(with: [.cpu, .memory, .network]))
                || (c.shows(.quota) && claudeUsage?.fiveHour != nil)
        // Jusqu'à 3 sessions, elles tiennent dans une colonne ; au-delà, elles ont leur page.
        case .sessions: activityVisible && agentSessions.count <= IslandPages.sessionsInColumn
        }
    }

    /// Pages du Général : celles choisies par l'utilisateur, sans les colonnes qui n'ont rien à montrer ;
    /// les colonnes peu remplies s'empilent quand la page manque de largeur (voir GeneralLayout.slots).
    var generalColumnPages: [[GeneralLayout.Slot]] {
        generalLayout.slots(where: isColumnShown, available: Double(wideWidth - 2 * Layout.wideInset),
                            height: { Double(self.columnHeight($0)) })
    }

    var portalRecent: Bool {
        Prefs.portalInIsland && PortalService.shared.recent.map { Date().timeIntervalSince($0.date) < 15 * 60 } ?? false
    }

    var pages: [IslandPage] {
        IslandPages.pages(generalCount: generalColumnPages.count, claudeWaiting: pendingPermission != nil && !claudeInline,
                          hasFiles: shelfVisible || portalRecent,
                          hasAgents: activityVisible && agentSessions.count > IslandPages.sessionsInColumn)
    }

    var currentPage: IslandPage { IslandPages.resolve(page, in: pages) }

    func showPage(_ target: IslandPage) {
        guard target != currentPage else { return }
        let all = pages
        pageStep = (all.firstIndex(of: target) ?? 0) >= (all.firstIndex(of: currentPage) ?? 0) ? 1 : -1
        page = target
    }

    func showPage(step: Int) {
        showPage(IslandPages.neighbor(of: currentPage, step: step, in: pages))
    }

    var onboardingHeight: CGFloat {
        switch onboarding?.step {
        case .features: Layout.onboardingFeatures
        default: Layout.onboardingPage
        }
    }

    /// Hauteur d'une colonne, titre compris.
    func columnHeight(_ c: GeneralLayout.Column) -> CGFloat {
        let title: CGFloat = 21
        switch c.kind {
        case .music:
            return 100
        case .today:
            let event: CGFloat = c.shows(.meeting) && agendaEvent != nil ? 34 : 0
            let flight: CGFloat = c.shows(.flight) && Prefs.flightWeather && flight != nil ? 48 : 0
            return title + event + flight + (event > 0 && flight > 0 ? 8 : 0)
        case .reminders:
            return title + CGFloat(min(agendaTasks.count, 3)) * 24 + (agendaTasks.count > 3 ? 16 : 0)
        case .shortcuts:
            return title + CGFloat(min(Prefs.shortcuts.count, 3)) * 29
        case .mac:
            // Une jauge par ligne (22 points, 4 d'écart) : processeur, mémoire, quota 5 h, réseau.
            let stats = Prefs.systemStats ? c.contents.intersection([.cpu, .memory, .network]).count : 0
            let rows = stats + (c.shows(.quota) && claudeUsage?.fiveHour != nil ? 1 : 0)
            return title + CGFloat(rows) * 22 + CGFloat(max(rows - 1, 0)) * 4
        case .sessions:
            return title + CGFloat(min(agentSessions.count, IslandPages.sessionsInColumn)) * 26
        }
    }

    /// Hauteur d'une page Général : celle de sa place la plus haute (deux colonnes empilées comptent ensemble).
    func generalHeight(_ slots: [GeneralLayout.Slot]) -> CGFloat {
        let heights = slots.map { slot in
            slot.columns.map(columnHeight).reduce(0, +) + CGFloat(GeneralLayout.stackGap) * CGFloat(max(slot.columns.count - 1, 0))
        }
        return max(heights.max() ?? 0, 44) + 4
    }

    /// Hauteur du contenu de la page courante (sans l'encoche ni les points).
    var widePageHeight: CGFloat {
        if textEntry == .clipboard { return Layout.clipboardPanel }
        let extra = (textEntry == .inbox ? Layout.quickAddRow : 0) + (cameraPreviewOn ? Layout.cameraPreview : 0)
        switch currentPage {
        case .general(let i):
            let columns = generalColumnPages
            let banner = i == 0 ? claudeBannerHeight : 0
            let body = columns.indices.contains(i) ? generalHeight(columns[i]) : (banner > 0 ? 0 : Layout.musicPlaceholder)
            return extra + banner + body
        case .claude:
            if pendingPermission?.isPlan == true { return extra + Layout.widePlan }
            return extra + max(permissionCardHeight - 8, Layout.permissionCard)
        case .files:
            return extra + Layout.filesPage
        case .agents:
            return extra + CGFloat(agentSessions.count) * Layout.agentLine
        }
    }

    // MARK: Blocs de l'île ouverte

    /// Ordre choisi dans les réglages.
    var sectionOrder: [ExpandedSection] { ExpandedSection.order(from: Prefs.expandedOrder) }

    /// Blocs à afficher, dans l'ordre choisi. Vide : l'île montre seulement « Rien en lecture ».
    var visibleSections: [ExpandedSection] { sectionOrder.filter(isVisible) }

    func isVisible(_ section: ExpandedSection) -> Bool {
        switch section {
        case .music: Prefs.showMusic && nowPlaying != nil
        case .agenda: agendaEvent != nil
        case .flight: Prefs.flightWeather && flight != nil
        case .reminders: !agendaTasks.isEmpty
        case .shelf: shelfVisible
        case .portal: Prefs.portalInIsland && PortalService.shared.recent.map { Date().timeIntervalSince($0.date) < 15 * 60 } ?? false
        case .agents: activityVisible
        case .shortcuts: Prefs.shortcutsInIsland && !Prefs.shortcuts.isEmpty
        case .claudeUsage: claudeUsage != nil
        case .systemStats: Prefs.systemStats
        }
    }

    /// Hauteur d'un bloc, espacement compris.
    func sectionHeight(_ section: ExpandedSection) -> CGFloat {
        switch section {
        case .music: Layout.musicBlock + (hasSyncedLyrics ? Layout.expandedLyrics : 0)
        case .agenda: Layout.agendaLine
        case .flight: Layout.flightBlock
        case .reminders: CGFloat(agendaTasks.count) * Layout.taskLine
        case .shelf: Layout.fileShelf
        case .portal: Layout.portalShelf
        case .agents: CGFloat(agentSessions.count) * Layout.agentLine
        case .shortcuts: Layout.shortcutsRow
        case .claudeUsage: Layout.usageLine
        case .systemStats: Layout.statsLine
        }
    }

    // MARK: Toasts

    func post(_ toast: Toast) {
        toastQueue.append(toast)
        if self.toast == nil { showNextToast() }
    }

    private func showNextToast() {
        guard !toastQueue.isEmpty else { toast = nil; return }
        toast = toastQueue.removeFirst()
        if Prefs.haptics { Haptics.tap() }
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            self?.showNextToast()
        }
    }
}

enum Layout {
    static let compactWing: CGFloat = 76
    static let expandedWidth: CGFloat = 520
    /// Ligne d'état et marges de la vue ouverte.
    static let expandedBase: CGFloat = 32
    /// Lecteur (pochette, titre, progression), espacement compris.
    static let musicBlock: CGFloat = 90
    /// « Rien en lecture », affiché seulement quand aucun bloc n'est visible.
    static let musicPlaceholder: CGFloat = 62
    static let expandedLyrics: CGFloat = 50
    static let lyricLine: CGFloat = 26
    static let compactLyricsWidth: CGFloat = 420
    static let portalShelf: CGFloat = 56
    static let agentLine: CGFloat = 34
    static let permissionCard: CGFloat = 66
    /// Plan de Claude Code : en-tête, texte à faire défiler, boutons.
    static let planCard: CGFloat = 330
    static let planFeedback: CGFloat = 38
    /// Carte de question : en-tête (agent, question), une ligne par choix, puis les boutons.
    static let questionHeader: CGFloat = 58
    static let questionOption: CGFloat = 34
    static let questionFooter: CGFloat = 30
    static let agendaLine: CGFloat = 32
    static let flightBlock: CGFloat = 44
    static let taskLine: CGFloat = 24
    static let fileShelf: CGFloat = 80
    static let shortcutsRow: CGFloat = 42
    static let usageLine: CGFloat = 28
    static let statsLine: CGFloat = 28
    static let quickAddRow: CGFloat = 52
    static let clipboardRow: CGFloat = 36
    /// Recherche et sept lignes d'historique.
    static let clipboardPanel: CGFloat = 300
    /// Barre de niveau (volume, luminosité) sous l'encoche.
    static let levelBar: CGFloat = 16
    static let cameraPreview: CGFloat = 150
    static let prompterWidth: CGFloat = 560
    /// Texte et commandes du prompteur, sous l'encoche.
    static let prompterHeight: CGFloat = 156
    static let topFlare: CGFloat = 10
    /// Île large : marges intérieures, hauteur de la page Général, rangée des points.
    static let wideInset: CGFloat = 26
    /// Marge des deux côtés de l'encoche (date à gauche, boutons à droite), plus près du bord.
    static let wingInset: CGFloat = 18
    static let wideTop: CGFloat = 10
    static let wideBottom: CGFloat = 12
    static let pageDots: CGFloat = 20
    /// Demande de Claude en haut du Général : autorisation sur une ligne, ou question et ses choix côte à côte.
    static let inlinePermission: CGFloat = 50
    static let inlineQuestion: CGFloat = 86
    /// Page Fichiers (titre et vignettes) et plan de Claude en pleine largeur.
    static let filesPage: CGFloat = 112
    /// Accueil : une page simple, ou la grille des fonctions.
    static let onboardingPage: CGFloat = 112
    static let onboardingFeatures: CGFloat = 150
    /// Éditeur du Général dans l'île : en-tête, cartes, réglages de la colonne choisie.
    static let generalEditor: CGFloat = 160
    static let widePlan: CGFloat = 250
    /// Taille fixe de la fenêtre transparente qui héberge l'île.
    static let panelSize = CGSize(width: 1100, height: 720)
}

struct NotchMetrics: Equatable {
    var width: CGFloat
    var height: CGFloat
    var hasNotch: Bool

    static let fallback = NotchMetrics(width: 200, height: 32, hasNotch: false)

    /// Lit la géométrie réelle de l'encoche ; sans encoche, simule une petite pilule.
    static func of(_ screen: NSScreen) -> NotchMetrics {
        let top = screen.safeAreaInsets.top
        // `defaults write io.github.phhrt.phare simulateNoNotch -bool YES` : teste le mode sans encoche sur un MacBook.
        if top > 0, !UserDefaults.standard.bool(forKey: "simulateNoNotch"), let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let width = screen.frame.width - left.width - right.width
            return NotchMetrics(width: width, height: top, hasNotch: true)
        }
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return NotchMetrics(width: 190, height: max(menuBar, 24), hasNotch: false)
    }
}

struct Toast: Equatable, Identifiable {
    enum Kind: Equatable {
        case power(pluggedIn: Bool, percent: Int)
        case lowBattery(percent: Int)
        case audioDevice(name: String, symbol: String, battery: HeadphoneBattery?)
        case portal(name: String, symbol: String)
        case agent(AgentEvent)
        case meeting(minutes: Int)
        case claudeUsage(percent: Int)
        /// Envoi mis en attente pour l'iPhone (nombre d'envois en attente).
        case portalOutgoing(waiting: Int)
        /// L'iPhone a récupéré tous les envois.
        case portalDelivered
        /// Tâche ajoutée dans l'Inbox, ou échec.
        case taskAdded
        case taskFailed
        /// Élément de l'historique recopié.
        case copied
        /// Roue de conversion : en cours, terminée (nombre de fichiers créés), échec.
        case converting
        case converted(count: Int)
        case convertFailed
        case updateAvailable(version: String)
    }
    let id = UUID()
    let kind: Kind
}

enum Haptics {
    static func tap() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }
}

/// Journal de debug dans ~/Library/Logs/Phare.log (activé seulement si ISLAND_DEBUG=1 ou le fichier existe déjà).
enum DebugLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Phare.log")

    static func write(_ message: String) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let line = "\(Date().formatted(.iso8601)) \(message)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        }
    }
}

/// Choix de l'écran qui porte l'île (et la carte d'écran verrouillé, l'arrivée Portal).
enum IslandScreens {
    @MainActor static var current: NSScreen? {
        let primary = NSScreen.screens.first // écran de la barre de menus
        switch Prefs.screen {
        case .notch:
            // MacBook fermé ou sans encoche : on se rabat sur l'écran principal.
            return NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? primary
        case .main:
            return primary
        case .mouse:
            let p = NSEvent.mouseLocation
            return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? primary
        }
    }
}
