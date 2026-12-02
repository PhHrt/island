import EventKit
import IslandCore
import ApplicationServices
import SwiftUI

struct GeneralSettings: View {
    @AppStorage(Prefs.Key.showMusic) private var showMusic = true
    @AppStorage(Prefs.Key.chargingToasts) private var chargingToasts = true
    @AppStorage(Prefs.Key.lowBatteryAlerts) private var lowBatteryAlerts = true
    @AppStorage(Prefs.Key.haptics) private var haptics = true
    @AppStorage(Prefs.Key.hoverToOpen) private var hoverToOpen = true
    @AppStorage(Prefs.Key.gestures) private var gestures = true
    @AppStorage(Prefs.Key.shortcuts) private var shortcutsStored = ""
    @AppStorage(Prefs.Key.shortcutsInIsland) private var shortcutsInIsland = true
    @AppStorage(Prefs.Key.claudeUsage) private var claudeUsage = true
    @AppStorage(Prefs.Key.claudeUsageAlerts) private var claudeUsageAlerts = true
    @AppStorage(Prefs.Key.levelHUD) private var levelHUD = true
    @AppStorage(Prefs.Key.keepAwakeButton) private var keepAwakeButton = true
    @AppStorage(Prefs.Key.keepAwakeForAgents) private var keepAwakeForAgents = true
    @AppStorage(Prefs.Key.systemStats) private var systemStats = true
    @AppStorage(Prefs.Key.flightWeather) private var flightWeather = true
    @AppStorage(Prefs.Key.wideLayout) private var wideLayout = true
    @AppStorage(Prefs.Key.replaceSystemHUD) private var replaceSystemHUD = true
    @State private var languageChanged = false
    @AppStorage(Prefs.Key.quickAdd) private var quickAdd = true
    @AppStorage(Prefs.Key.inboxList) private var inboxList = ""
    @AppStorage(Prefs.Key.clipboardHistory) private var clipboardHistory = true
    @AppStorage(Prefs.Key.convertWheel) private var convertWheel = true
    @Environment(IslandModel.self) private var islandModel
    @State private var availableShortcuts: [String]?
    @AppStorage(Prefs.Key.showMenuBarIcon) private var showMenuBarIcon = true
    @AppStorage(Prefs.Key.lyrics) private var lyrics = true
    @AppStorage(Prefs.Key.lyricsInCompact) private var lyricsInCompact = true
    @AppStorage(Prefs.Key.weather) private var weather = true
    @AppStorage(Prefs.Key.weatherPlace) private var weatherPlace = ""
    @AppStorage(Prefs.Key.weatherLatitude) private var weatherLatitude = 48.8534
    @AppStorage(Prefs.Key.weatherLongitude) private var weatherLongitude = 2.3488
    @AppStorage(Prefs.Key.audioDeviceToasts) private var audioDeviceToasts = true
    @AppStorage(Prefs.Key.agentAlerts) private var agentAlerts = true
    @AppStorage(Prefs.Key.agentSounds) private var agentSounds = true
    @AppStorage(Prefs.Key.agentActivity) private var agentActivity = true
    @AppStorage(Prefs.Key.agentPermissions) private var agentPermissions = true
    @AppStorage(Prefs.Key.agentCharacter) private var agentCharacter = true
    @AppStorage(Prefs.Key.theme) private var theme = Prefs.Theme.dark.rawValue
    @AppStorage(Prefs.Key.screen) private var screen = Prefs.ScreenChoice.notch.rawValue
    @AppStorage(Prefs.Key.notchlessPillVisible) private var notchlessPill = false
    @AppStorage(Prefs.Key.agenda) private var agenda = true
    @AppStorage(Prefs.Key.meetingToasts) private var meetingToasts = true
    @AppStorage(Prefs.Key.reminders) private var reminders = true
    @AppStorage(Prefs.Key.remindersCount) private var remindersCount = 3
    @AppStorage(Prefs.Key.shelf) private var shelf = true
    @AppStorage(Prefs.Key.expandedOrder) private var expandedOrder = ""
    @AppStorage(Prefs.Key.portalInIsland) private var portalInIsland = true
    @AppStorage(Prefs.Key.callControls) private var callControls = true

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var loginError: String?
    @State private var placeQuery = ""
    @State private var placeResults: [OpenMeteoGeocoding.Place] = []

    private func setShortcuts(_ names: [String]) {
        shortcutsStored = IslandShortcuts.serialize(names)
    }

    var body: some View {
        Form {
            Section("Général") {
                Toggle("Lancer Phare à l'ouverture de session", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        loginError = LaunchAtLogin.set(on)
                        launchAtLogin = LaunchAtLogin.isEnabled
                    }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
                Toggle("Icône dans la barre de menus", isOn: $showMenuBarIcon)
                Toggle("Ouvrir l'île au survol", isOn: $hoverToOpen)
                Toggle("Volume et luminosité sous l'encoche", isOn: $levelHUD)
                Toggle("Remplacer l'affichage de macOS (touches volume, muet, luminosité)", isOn: $replaceSystemHUD)
                    .disabled(!levelHUD)
                if levelHUD, replaceSystemHUD, !AXIsProcessTrusted() {
                    HStack {
                        Text("Phare a besoin de l'autorisation Accessibilité pour intercepter ces touches.")
                            .font(.caption).foregroundStyle(.orange)
                        Spacer()
                        Button("Ouvrir les réglages") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                        .controlSize(.small)
                    }
                }
                Text("Phare applique le changement lui-même et seule sa barre s'affiche. Une sortie sans volume réglable, un écran externe ou ⌥ seul restent gérés par macOS ; Phare quitté, les touches redeviennent normales.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Bouton « Mac éveillé » dans l'île ouverte", isOn: $keepAwakeButton)
                Toggle("Garder le Mac éveillé pendant qu'une session Claude Code travaille", isOn: $keepAwakeForAgents)
                Text("Tasse orange : Mac et écran gardés éveillés à la main (clic droit pour une durée). Tasse bleue : une session Claude Code travaille, le Mac ne se met pas en veille mais l'écran peut s'éteindre ; 15 minutes après son dernier signal, la veille reprend.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Gestes à deux doigts sur l'île", isOn: $gestures)
                if gestures {
                    Text("Sur le trackpad, la souris sur l'île : glisser vers la gauche pour le morceau suivant, vers la droite pour le précédent, vers le bas pour ouvrir l'île, vers le haut pour la fermer.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Retour haptique", isOn: $haptics)
                if AppUpdater.shared.isAvailable {
                    Toggle("Rechercher automatiquement les mises à jour", isOn: Binding(
                        get: { AppUpdater.shared.automaticallyChecks }, set: { AppUpdater.shared.automaticallyChecks = $0 }))
                    Button("Rechercher maintenant") { AppUpdater.shared.checkForUpdates() }
                }
            }
            Section("Apparence") {
                Toggle("Île large en pages (prototype)", isOn: $wideLayout)
                Text("L'île s'ouvre en largeur : une page Général en colonnes (l'ordre des blocs ci-dessous), et une page qui apparaît quand Claude attend une réponse, quand l'étagère a des fichiers ou quand des sessions tournent. Points ou deux doigts pour changer de page.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Langue", selection: Binding(get: { AppLanguage.current }, set: { AppLanguage.current = $0; languageChanged = true })) {
                    Text("Automatique (langue du Mac)").tag("")
                    Text(verbatim: "Français").tag("fr")
                    Text(verbatim: "English").tag("en")
                }
                if languageChanged {
                    HStack {
                        Text("S'applique au prochain lancement de Phare.").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Relancer Phare") { AppLanguage.relaunch() }.controlSize(.small)
                    }
                }
                Picker("Matière de l'île ouverte", selection: $theme) {
                    ForEach(Prefs.Theme.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("Écran", selection: $screen) {
                    ForEach(Prefs.ScreenChoice.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Toggle("Sans encoche : garder une petite île visible au repos", isOn: $notchlessPill)
                Text("Sur un écran externe ou MacBook fermé, l'île apparaît quand il se passe quelque chose ou quand la souris touche le haut de l'écran, au centre.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if wideLayout {
                Section("Page Général") {
                    // Même éditeur que dans l'île : colonnes, largeur, contenu, page.
                    GeneralEditor(inSettings: true)
                        .padding(14)
                        .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22, style: .continuous))
                        .environment(\.colorScheme, .dark)
                    HStack {
                        Text("Glisse les colonnes pour les réordonner, ✕ pour en masquer une, clic pour sa largeur, son contenu et sa page. Une colonne n'apparaît que lorsqu'elle a quelque chose à montrer.")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Modifier dans l'île") { islandModel.editingGeneral = true }
                    }
                }
            } else {
            Section("Île ouverte") {
                let order = ExpandedSection.order(from: expandedOrder)
                ForEach(Array(order.enumerated()), id: \.element) { index, section in
                    HStack(spacing: 10) {
                        Image(systemName: section.symbol).frame(width: 18).foregroundStyle(.secondary)
                        Toggle(section.label, isOn: visibility(section))
                        Spacer()
                        Button { move(section, by: -1) } label: { Image(systemName: "chevron.up") }
                            .disabled(index == 0)
                            .help("Monter")
                        Button { move(section, by: 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(index == order.count - 1)
                            .help("Descendre")
                    }
                    .buttonStyle(.borderless)
                }
                Button("Ordre par défaut") {
                    expandedOrder = ExpandedSection.serialize(ExpandedSection.defaultOrder)
                }
                .disabled(order == ExpandedSection.defaultOrder)
                Text(wideLayout
                     ? "Un bloc coché n'apparaît que lorsqu'il a quelque chose à montrer. La réunion et le vol partagent la colonne Aujourd'hui, le quota et les mesures la colonne Mac. Si les colonnes ne tiennent pas dans la largeur, le Général continue sur une deuxième page."
                     : "Un bloc coché n'apparaît que lorsqu'il a quelque chose à montrer. La ligne du bas (date, météo, sortie audio, batterie) reste toujours affichée, et une demande d'autorisation de Claude Code passe toujours en premier.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            }
            Section("Micro et caméra") {
                Toggle("Boutons micro et caméra dans l'île ouverte", isOn: $callControls)
                Text("Micro orange : une app l'écoute. Un clic le coupe pour tout le Mac (barré rouge, et « Muet » sous l'encoche tant qu'une app écoute) ; un autre clic le rallume. Phare le rallume toujours en quittant. Caméra verte : une app l'utilise ; un clic ouvre un aperçu en miroir, qui s'éteint quand l'île se referme.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Musique") {
                Toggle("Afficher la lecture en cours", isOn: $showMusic)
                Toggle("Paroles synchronisées (LRCLib)", isOn: $lyrics)
                Toggle("Ligne de paroles sous l'encoche", isOn: $lyricsInCompact)
                    .disabled(!lyrics)
                Text("Seuls le titre, l'artiste, l'album et la durée sont envoyés à LRCLib. Désactivé : aucun appel réseau.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Audio") {
                Toggle("Annoncer les écouteurs Bluetooth connectés", isOn: $audioDeviceToasts)
            }
            Section("Agents IA") {
                Toggle("Signaler la fin d'une tâche et les décisions attendues", isOn: $agentAlerts)
                Toggle("Jouer un son", isOn: $agentSounds)
                    .disabled(!agentAlerts)
                Toggle("Afficher l'activité en cours (vue ouverte)", isOn: $agentActivity)
                Toggle("Personnage animé à côté de l'activité", isOn: $agentCharacter)
                    .disabled(!agentActivity)
                Toggle("Autoriser, refuser et répondre aux questions depuis l'île", isOn: $agentPermissions)
                Toggle("Quota Claude (5 heures et 7 jours) dans l'île ouverte", isOn: $claudeUsage)
                Toggle("Prévenir à 80 % et 95 % du quota de 5 heures", isOn: $claudeUsageAlerts)
                    .disabled(!claudeUsage)
                ForEach(AgentKind.allCases) { AgentConnectionRow(kind: $0) }
                Text("Les sessions de chaque agent connecté arrivent dans l'île, avec sa pastille. Claude Code et Codex se règlent depuis l'île (autorisations ; questions et plans pour Claude) ; Gemini CLI prévient seulement et ramène au terminal. Voir docs/AGENT-HOOKS.md.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Agenda et Rappels") {
                Toggle("Prochaine réunion dans l'île ouverte", isOn: $agenda)
                Toggle("Prévenir 5 minutes avant une réunion", isOn: $meetingToasts)
                    .disabled(!agenda)
                if agenda, EKEventStore.authorizationStatus(for: .event) == .denied {
                    accessDenied(String(localized: "Phare n'a pas accès à Calendrier."), reminders: false)
                }
                Toggle("Rappels du jour (cocher depuis l'île)", isOn: $reminders)
                Stepper(String(localized: "Rappels affichés : \(remindersCount)"), value: $remindersCount, in: 1...5)
                    .disabled(!reminders)
                if reminders, EKEventStore.authorizationStatus(for: .reminder) == .denied {
                    accessDenied(String(localized: "Phare n'a pas accès à Rappels."), reminders: true)
                }
                Toggle("Ajout rapide dans l'Inbox (bouton + et ⌥⌘I)", isOn: $quickAdd)
                Picker("Liste de l'ajout rapide", selection: $inboxList) {
                    Text("Automatique (liste « Inbox », sinon celle par défaut)").tag("")
                    ForEach(islandModel.reminderListNames(), id: \.self) { Text($0).tag($0) }
                }
                .disabled(!quickAdd)
                Text("Tape une tâche ; une date en français ou en anglais (« demain à 14h », « friday at 2pm ») devient son échéance, avec une alerte si l'heure est donnée. Le raccourci ⌥⌘I s'applique au prochain lancement de Phare.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Lus sur le Mac avec EventKit, rien n'est envoyé. Les événements « toute la journée » et les invitations refusées sont ignorés. « Rejoindre » apparaît quand l'événement contient un lien Meet, Teams, Zoom, Webex, Whereby ou FaceTime.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Météo de vol") {
                Toggle("Avis météo pour le prochain vol de l'agenda", isOn: $flightWeather)
                Text(FlightWeatherProvider.configSummary)
                    .font(.caption).foregroundStyle(.secondary)
                Text("METAR et TAF d'aviationweather.gov (seuls les codes des terrains partent sur le réseau), comparés aux minima élève (ni orage, cumulonimbus, brouillard, neige, grêle ni givre), relus toutes les 30 minutes quand un vol est prévu dans les 48 heures. Avis indicatif : la décision revient à l'instructeur.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Raccourcis") {
                let chosen = IslandShortcuts.parse(shortcutsStored)
                ForEach(Array(chosen.enumerated()), id: \.element) { index, name in
                    HStack(spacing: 10) {
                        Image(systemName: IslandShortcuts.symbol(for: name)).frame(width: 18).foregroundStyle(.secondary)
                        Text(name)
                        Spacer()
                        Button { setShortcuts(IslandShortcuts.moving(name, by: -1, in: chosen)) } label: { Image(systemName: "chevron.up") }
                            .disabled(index == 0).help("Monter")
                        Button { setShortcuts(IslandShortcuts.moving(name, by: 1, in: chosen)) } label: { Image(systemName: "chevron.down") }
                            .disabled(index == chosen.count - 1).help("Descendre")
                        Button { setShortcuts(IslandShortcuts.toggling(name, in: chosen)) } label: { Image(systemName: "minus.circle") }
                            .help("Retirer de l'île")
                    }
                }
                if let availableShortcuts {
                    let others = availableShortcuts.filter { !chosen.contains($0) }
                    Menu("Ajouter un raccourci") {
                        ForEach(others, id: \.self) { name in
                            Button(name) { setShortcuts(IslandShortcuts.toggling(name, in: chosen)) }
                        }
                    }
                    .disabled(others.isEmpty || chosen.count >= IslandShortcuts.maxCount)
                } else {
                    ProgressView().controlSize(.small)
                }
                Text(String(localized: "Jusqu'à \(IslandShortcuts.maxCount) raccourcis de l'app Raccourcis, en boutons dans l'île ouverte. Un clic lance le raccourci ; ✓ quand il a fini, ! en cas d'erreur (détail au survol)."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .task { availableShortcuts = await ShortcutsProvider.available() }
            Section("Presse-papiers") {
                Toggle("Historique du presse-papiers (bouton et ⌥⌘V)", isOn: $clipboardHistory)
                Text("Les 20 derniers éléments copiés (texte, images, fichiers), en mémoire seulement : rien n'est écrit sur le disque, tout disparaît en quittant Phare. Les mots de passe ne sont jamais gardés (copies marquées confidentielles, gestionnaires de mots de passe). Recherche, ↑ ↓ et Entrée pour recopier.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Roue de conversion") {
                Toggle("Convertir en faisant glisser un fichier puis ⇧", isOn: $convertWheel)
                Text("Commence à faire glisser un ou plusieurs fichiers (Finder, bureau), appuie sur ⇧ : une roue de formats s'ouvre sous le pointeur. Lâche sur un format pour convertir, au centre pour annuler. Le résultat est enregistré à côté de l'original, qui n'est jamais modifié, et rejoint l'étagère. Images (JPEG, PNG, HEIC, TIFF, PDF), PDF (images, texte), documents (Word, RTF, texte, HTML, PDF), vidéos (MP4, MOV, son). Tout se fait sur ce Mac.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Étagère") {
                Toggle("Déposer des fichiers sur l'île", isOn: $shelf)
                Text("Glisse des fichiers sur l'encoche pour les garder à portée, puis reprends-les en les glissant ailleurs (copie) ou envoie-les en AirDrop. L'étagère garde le chemin des fichiers, pas une copie : un fichier supprimé ou déplacé en disparaît. 20 fichiers au plus.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Météo") {
                Toggle("Afficher la météo (Open-Meteo)", isOn: $weather)
                LabeledContent("Ville", value: weatherPlace)
                TextField("Rechercher une ville", text: $placeQuery)
                    .onSubmit { search() }
                    .disabled(!weather)
                ForEach(placeResults, id: \.displayName) { place in
                    Button(place.displayName) {
                        weatherPlace = place.displayName
                        weatherLatitude = place.latitude
                        weatherLongitude = place.longitude
                        placeResults = []
                        placeQuery = ""
                    }
                    .buttonStyle(.link)
                }
            }
            Section("Batterie") {
                Toggle("Afficher le branchement / débranchement", isOn: $chargingToasts)
                Toggle("Alertes batterie faible (20 %, 10 %)", isOn: $lowBatteryAlerts)
            }
            Section {
                Text("Sans icône dans la barre de menus, un clic droit sur l'île ouvre les réglages.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func search() {
        let q = placeQuery
        Task { placeResults = await WeatherProvider.searchPlaces(q) }
    }

    private func move(_ section: ExpandedSection, by offset: Int) {
        let order = ExpandedSection.order(from: expandedOrder)
        expandedOrder = ExpandedSection.serialize(ExpandedSection.moving(section, by: offset, in: order))
    }


    /// Case « afficher » d'un bloc : reprend le réglage de la fonction elle-même quand il existe.
    private func visibility(_ section: ExpandedSection) -> Binding<Bool> {
        switch section {
        case .music: $showMusic
        case .agenda: $agenda
        case .flight: $flightWeather
        case .reminders: $reminders
        case .shelf: $shelf
        case .portal: $portalInIsland
        case .agents: $agentActivity
        case .shortcuts: $shortcutsInIsland
        case .claudeUsage: $claudeUsage
        case .systemStats: $systemStats
        }
    }

    private func accessDenied(_ message: String, reminders: Bool) -> some View {
        HStack {
            Text(message).font(.caption).foregroundStyle(.orange)
            Spacer()
            Button("Ouvrir les Réglages") { AgendaProvider.openPrivacySettings(reminders: reminders) }
                .controlSize(.small)
        }
    }
}

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Général", systemImage: "gearshape") { GeneralSettings() }
            Tab("Égaliseur", systemImage: "slider.vertical.3") { EqualizerSettings() }
            Tab("Écran verrouillé", systemImage: "lock.display") { LockScreenSettings() }
            Tab("Prompteur", systemImage: "text.aligncenter") { PrompterSettings() }
            Tab("Portal", systemImage: "iphone.and.arrow.forward") { PortalSettings() }
            Tab("Diagnostics", systemImage: "stethoscope") { DiagnosticsView() }
        }
        .frame(width: 620, height: 600)
    }
}


/// Langue de Phare, indépendante de celle du Mac (comme le réglage « Langue » par app de macOS) :
/// vide = langue du Mac. Prise en compte au lancement suivant.
enum AppLanguage {
    static var current: String {
        get { (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String])?.first ?? "" }
        set {
            if newValue.isEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
            else { UserDefaults.standard.set([newValue], forKey: "AppleLanguages") }
        }
    }

    static func relaunch() {
        let url = Bundle.main.bundleURL
        // Une seconde plus tard, le temps que cette instance se ferme.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 1; open \"\(url.path)\""]
        try? task.run()
        NSApp.terminate(nil)
    }
}

/// Une ligne par agent : connecté, à connecter, ou absent du Mac. Connecter ajoute les hooks de Phare au fichier
/// de l'agent (copie de sauvegarde à côté) ; déconnecter ne retire que ceux de Phare.
private struct AgentConnectionRow: View {
    let kind: AgentKind
    @State private var connected = false
    @State private var installed = false
    @State private var confirm = false
    @State private var error: String?

    private var connector: AgentConnector { AgentConnector(kind) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                AgentDot(kind: kind)
                Text(kind.productName)
                Spacer()
                Text(status)
                    .font(.callout)
                    .foregroundStyle(connected ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                if connected || installed {
                    Button(connected ? "Déconnecter" : "Connecter") { confirm = true }
                }
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.orange)
            }
            if connected, connector.statusLineTakenByOther {
                Text("Ta ligne d'état de Claude Code n'est pas celle de Phare : le quota Claude ne peut pas s'afficher.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: reload)
        .confirmationDialog(connected ? String(localized: "Déconnecter \(kind.productName) ?")
                                      : String(localized: "Connecter \(kind.productName) ?"), isPresented: $confirm) {
            Button(connected ? "Déconnecter" : "Connecter") {
                do {
                    try connected ? connector.disconnect() : connector.connect()
                    error = nil
                } catch {
                    self.error = error.localizedDescription
                }
                reload()
            }
        } message: {
            Text(connected
                 ? String(localized: "Phare retire seulement ses propres hooks de \(connector.displayPath) ; tes autres réglages ne bougent pas. Une copie de sauvegarde est gardée à côté.")
                 : String(localized: "Phare ajoute ses hooks à \(connector.displayPath) ; tes autres réglages ne bougent pas. Une copie de sauvegarde est gardée à côté. Les sessions déjà ouvertes les prennent en compte au prochain démarrage."))
        }
    }

    private var status: String {
        connected ? String(localized: "Connecté") : installed ? String(localized: "Détecté") : String(localized: "Non installé")
    }

    private func reload() {
        connected = connector.isConnected
        installed = connector.isInstalled
    }
}
