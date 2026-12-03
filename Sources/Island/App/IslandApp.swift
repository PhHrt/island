import AppKit
import Carbon.HIToolbox
import IslandCore
import SwiftUI

@main
struct IslandApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage(Prefs.Key.showMenuBarIcon) private var showMenuBarIcon = true

    init() {
        LegacyMigration.run()
        Prefs.registerDefaults()
    }

    var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            Button(delegate.model.prompterOn ? "Fermer le prompteur" : "Prompteur") {
                delegate.model.prompterOn ? delegate.model.stopPrompter() : delegate.model.startPrompter()
            }
            Button("Ajouter une tâche dans l'Inbox") { delegate.model.beginTextEntry(.inbox) }
                .keyboardShortcut("i", modifiers: [.command, .option])
            Button("Historique du presse-papiers") { delegate.model.beginTextEntry(.clipboard) }
                .keyboardShortcut("v", modifiers: [.command, .option])
            Button("Envoyer le presse-papiers à l'iPhone") { PortalService.shared.sendClipboardToPhone() }
            Button(delegate.model.keepAwakeManual ? "Laisser le Mac se mettre en veille" : "Garder le Mac éveillé") {
                delegate.model.keepAwakeManual ? delegate.model.stopKeepAwake() : delegate.model.setKeepAwake(nil)
            }
            if AppUpdater.shared.isAvailable {
                Button("Rechercher les mises à jour…") { AppUpdater.shared.checkForUpdates() }
            }
            Divider()
            SettingsLink { Text("Réglages…") }
                .keyboardShortcut(",")
            Divider()
            Button("Quitter Phare") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(nsImage: PhareGlyph.image(height: 18))
                .accessibilityLabel("Phare")
        }
        Settings {
            SettingsView().environment(delegate.model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = IslandModel()
    private var panel: IslandPanelController?
    private var nowPlaying: NowPlayingProvider?
    private var battery: BatteryProvider?
    private var lyrics: LyricsProvider?
    private var audio: AudioOutputProvider?
    private var weather: WeatherProvider?
    private var focus: FocusProvider?
    private var eq: EQEngine?
    private var lockScreen: LockScreenController?
    private let arrival = PortalArrivalController()
    private var agentSignals: AgentSignalCenter?
    private var agentAlerts: AgentAlertProvider?
    private var agentActivity: AgentActivityProvider?
    private var agentPermissions: AgentPermissionProvider?
    private var agenda: AgendaProvider?
    private var shelf: ShelfProvider?
    private var callDevices: CallDevicesProvider?
    private var shortcuts: ShortcutsProvider?
    private var claudeUsage: ClaudeUsageProvider?
    private var levels: LevelHUDProvider?
    private var keepAwake: KeepAwakeProvider?
    private var stats: SystemStatsProvider?
    private var flightWeather: FlightWeatherProvider?
    private var mediaKeys: MediaKeyInterceptor?
    private var quickAddHotKey: GlobalHotKey?
    private var clipboardHotKey: GlobalHotKey?
    private var clipboard: ClipboardProvider?
    private var convertWheel: ConvertWheelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        panel = IslandPanelController(model: model)

        let lp = LyricsProvider(model: model)
        lyrics = lp

        let np = NowPlayingProvider(model: model)
        np.onChange = { [weak lp] track in lp?.trackChanged(track) }
        np.start()
        nowPlaying = np

        let ap = AudioOutputProvider(model: model)
        ap.start()
        audio = ap

        let wp = WeatherProvider(model: model)
        wp.start()
        weather = wp

        let fp = FocusProvider(model: model)
        fp.start()
        focus = fp

        let engine = EQEngine()
        engine.start()
        eq = engine

        let lock = LockScreenController(model: model)
        lock.start()
        lockScreen = lock

        let portal = PortalService.shared
        portal.model = model
        portal.onArrival = { [weak self] item in self?.arrival.show(item) }
        portal.applyPreference()

        let ag = AgendaProvider(model: model)
        ag.start()
        agenda = ag

        let sp = ShelfProvider(model: model)
        sp.start()
        shelf = sp

        shortcuts = ShortcutsProvider(model: model)

        // ⌥⌘I, de n'importe où : ouvre l'île sur l'ajout rapide.
        if Prefs.quickAdd {
            quickAddHotKey = GlobalHotKey(id: 1, keyCode: kVK_ANSI_I, modifiers: cmdKey | optionKey) { [weak self] in
                self?.model.beginTextEntry(.inbox)
            }
        }

        let wheel = ConvertWheelController(model: model)
        wheel.start()
        convertWheel = wheel

        let cb = ClipboardProvider(model: model)
        cb.start()
        clipboard = cb
        // ⌥⌘V, de n'importe où : ouvre l'historique du presse-papiers.
        if Prefs.clipboardHistory {
            clipboardHotKey = GlobalHotKey(id: 2, keyCode: kVK_ANSI_V, modifiers: cmdKey | optionKey) { [weak self] in
                self?.model.beginTextEntry(.clipboard)
            }
        }

        let st = SystemStatsProvider(model: model)
        st.start()
        stats = st

        let keys = MediaKeyInterceptor(model: model)
        keys.start()
        mediaKeys = keys

        let fw = FlightWeatherProvider(model: model)
        fw.start()
        flightWeather = fw

        let awake = KeepAwakeProvider(model: model)
        awake.start()
        keepAwake = awake

        let lv = LevelHUDProvider(model: model)
        lv.start()
        levels = lv

        let calls = CallDevicesProvider(model: model)
        calls.start()
        callDevices = calls

        let bat = BatteryProvider(model: model)
        bat.start()
        battery = bat

        let signals = AgentSignalCenter()
        let alerts = AgentAlertProvider(model: model)
        let activity = AgentActivityProvider(model: model)
        let permissions = AgentPermissionProvider(model: model)
        signals.subscribe { [weak alerts] in alerts?.handle($0) }
        signals.subscribe { [weak activity] in activity?.handle($0) }
        signals.subscribe { [weak permissions] in permissions?.handle($0) }
        let usage = ClaudeUsageProvider(model: model)
        signals.subscribe { [weak usage] in usage?.handle($0) }
        usage.start()
        claudeUsage = usage
        signals.start()
        activity.start()
        permissions.start()
        agentSignals = signals
        agentAlerts = alerts
        agentActivity = activity
        agentPermissions = permissions

        AgentConnector.refreshIfConnected()
        AppUpdater.shared.start(model: model)

        // Premier lancement : l'accueil sort de l'encoche, après un court instant.
        if !Prefs.onboardingDone {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.model.startOnboarding() }
        }

        // Commandes de debug (`scripts/island-debug.sh …`). N'importe quel programme du Mac peut poster une
        // notification distribuée : elles ne sont donc actives que si on l'a demandé explicitement avec
        // `defaults write io.github.phhrt.phare debugCommands -bool YES` (jamais dans une version distribuée).
        guard UserDefaults.standard.bool(forKey: "debugCommands") else { return }
        DistributedNotificationCenter.default().addObserver(forName: .init("io.github.phhrt.phare.debug"), object: nil,
                                                            queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self else { return }
                let command = note.object as? String ?? ""
                // `eq:<bundle id>:<préréglage>` active l'EQ d'une app, `eq-off:<bundle id>` le coupe.
                if command.hasPrefix("eq:") || command.hasPrefix("eq-off:") {
                    let parts = command.split(separator: ":").map(String.init)
                    guard parts.count >= 2 else { return }
                    let app = parts[1]
                    if parts[0] == "eq-off" {
                        EQStore.shared.update(app) { $0.enabled = false }
                    } else if let preset = Equalizer.presets.first(where: { $0.name == (parts.count > 2 ? parts[2] : "Basses") }) {
                        EQStore.shared.update(app) { $0.enabled = true; $0.gains = preset.gains; $0.preset = preset.name }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        DebugLog.write("eq status \(app): \(EQStore.shared.engineStatus[app]?.label ?? "aucun")")
                    }
                    return
                }
                // `shelf-add:<chemin>` pose un fichier sur l'étagère, comme un glisser-déposer.
                if command.hasPrefix("shelf-add:") {
                    self.model.addToShelf([URL(fileURLWithPath: String(command.dropFirst("shelf-add:".count)))])
                    return
                }
                switch command {
                case "mic-toggle": self.model.toggleMicMute()
                case "inbox": self.model.beginTextEntry(.inbox)
                case _ where command.hasPrefix("flight-demo:"):
                    // `flight-demo:<heures>` : vol fictif d'une heure dans N heures, avec la vraie météo.
                    self.flightWeather?.demo(inHours: Double(command.dropFirst("flight-demo:".count)) ?? 12)
                case "flight-refresh":
                    self.flightWeather?.refresh(force: true)
                case _ where command.hasPrefix("wheel-demo:"):
                    self.convertWheel?.demo(URL(fileURLWithPath: String(command.dropFirst("wheel-demo:".count))), hovered: 1)
                case _ where command.hasPrefix("convert:"):
                    // `convert:<format>:<chemin>` : conversion directe, pour tester le moteur sans la roue.
                    let parts = command.split(separator: ":", maxSplits: 2).map(String.init)
                    guard parts.count == 3, let target = Conversion.Target(rawValue: parts[1]) else { return }
                    Task {
                        do {
                            let made = try await Converter.convert(URL(fileURLWithPath: parts[2]), to: target)
                            DebugLog.write("convert -> \(made.map(\.lastPathComponent))")
                        } catch {
                            DebugLog.write("convert échec : \(error.localizedDescription)")
                        }
                    }
                case "clipboard": self.model.beginTextEntry(.clipboard)
                case _ where command.hasPrefix("inbox-add:"):
                    if let task = QuickTask.parse(String(command.dropFirst("inbox-add:".count))) {
                        DebugLog.write("inbox-add -> \(self.model.addInboxTask(task))")
                    }
                case "awake": self.model.keepAwakeManual ? self.model.stopKeepAwake() : self.model.setKeepAwake(nil)
                case _ where command.hasPrefix("phone-send:"):
                    PortalService.shared.sendToPhone([URL(fileURLWithPath: String(command.dropFirst("phone-send:".count)))])
                case "phone-clipboard": PortalService.shared.sendClipboardToPhone()
                case _ where command.hasPrefix("shortcut:"):
                    self.model.runShortcut(String(command.dropFirst("shortcut:".count)))
                case "prompter": self.model.prompterOn ? self.model.stopPrompter() : self.model.startPrompter()
                case "prompter-pause": self.model.togglePrompterPause()
                case _ where command.hasPrefix("layout-demo:"):
                    let spec = String(command.dropFirst("layout-demo:".count))
                    self.model.startLayoutDemo(spec)
                    // Laisser l'île s'ouvrir et se dessiner avant de mesurer.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        DebugLog.write(self.model.layoutReport(spec: spec))
                    }
                case "layout-demo-end": self.model.endLayoutDemo()
                case "hold":
                    // L'île reste ouverte pour une capture : `screencapture -l <fenêtre>` ne montre qu'elle.
                    self.model.debugHold.toggle()
                    if self.model.debugHold { self.model.isExpanded = true }
                    DebugLog.write("hold=\(self.model.debugHold) fenêtre=\(self.panel?.windowNumber ?? 0)")
                case "shelf-clear": self.model.clearShelf()
                case "onboarding": self.model.startOnboarding()
                case "edit-general": self.model.editingGeneral.toggle()
                case "check-updates": AppUpdater.shared.checkInBackground()
                // `settings` / `settings-close` : ouvre ou ferme la fenêtre des réglages (captures).
                case "settings":
                    self.model.openSettingsWindow()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        let w = NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.titled) }
                        DebugLog.write("réglages fenêtre=\(w?.windowNumber ?? 0)")
                    }
                case "settings-close":
                    NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }.forEach { $0.close() }
                // `appearance:light|dark|system` : simule le thème de macOS pour Phare seul.
                case _ where command.hasPrefix("appearance:"):
                    switch command.dropFirst("appearance:".count) {
                    case "light": NSApp.appearance = NSAppearance(named: .aqua)
                    case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
                    default: NSApp.appearance = nil
                    }
                // `onboarding-preview:<n>` : montre l'étape n sans rien appliquer ; `onboarding-cancel` ferme sans rien changer.
                case _ where command.hasPrefix("onboarding-preview:"):
                    var state = self.model.onboarding ?? OnboardingState()
                    state.index = Int(command.dropFirst("onboarding-preview:".count)) ?? 0
                    self.model.onboarding = state
                case "onboarding-cancel":
                    self.model.onboarding = nil
                    self.model.isExpanded = false
                case "brightness-down": self.mediaKeys?.simulate(.brightnessDown)
                case "brightness-up": self.mediaKeys?.simulate(.brightnessUp)
                case "page-next": self.model.showPage(step: 1)
                case "page-prev": self.model.showPage(step: -1)
                case "toggle":
                    self.model.isExpanded.toggle()
                    DebugLog.write("debug toggle -> \(self.model.isExpanded) mode=\(self.model.mode)")
                case "toast": self.model.post(Toast(kind: .power(pluggedIn: true, percent: self.model.battery?.percent ?? 80)))
                case "login-on", "login-off":
                    let error = LaunchAtLogin.set(command == "login-on")
                    DebugLog.write("launch at login -> \(LaunchAtLogin.isEnabled) \(error ?? "")")
                case "portal-info":
                    // Lien d'appairage et port, pour tester avec `portal-send` (journal local uniquement).
                    DebugLog.write("portal-info \(PortalService.shared.pairing?.url.absoluteString ?? "-") port=\(PortalService.shared.port ?? 0)")
                case "lock-preview":
                    // Aperçu de la carte d'écran verrouillé, sans verrouiller (5 s).
                    self.lockScreen?.show(onLockScreen: false)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.lockScreen?.hidePreview() }
                case "headphones":
                    // Rejoue l'annonce « écouteurs connectés » pour la sortie courante.
                    if let d = self.model.audio.current {
                        let b = AudioOutputProvider.battery(forDeviceNamed: d.name)
                        DebugLog.write("headphones: \(d.name) transport=\(d.transport) battery=\(String(describing: b))")
                        self.model.post(Toast(kind: .audioDevice(name: d.name, symbol: d.symbol, battery: b)))
                    }
                default: break
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        nowPlaying?.stop()
        callDevices?.stop()
        keepAwake?.stop()
        eq?.stop()
        agentPermissions?.stop()
        agentSignals?.stop()
    }
}
