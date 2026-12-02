import Foundation
import IslandCore
import ServiceManagement

/// Réglages persistés dans UserDefaults. Les vues utilisent @AppStorage avec les mêmes clés.
enum Prefs {
    enum Key {
        static let showMusic = "showMusic"
        static let chargingToasts = "chargingToasts"
        static let lowBatteryAlerts = "lowBatteryAlerts"
        static let haptics = "haptics"
        static let hoverToOpen = "hoverToOpen"
        static let showMenuBarIcon = "showMenuBarIcon"
        // Phase 2
        static let lyrics = "lyrics"
        static let lyricsInCompact = "lyricsInCompact"
        static let weather = "weather"
        static let weatherPlace = "weatherPlace"
        static let weatherLatitude = "weatherLatitude"
        static let weatherLongitude = "weatherLongitude"
        static let audioDeviceToasts = "audioDeviceToasts"
        static let agentAlerts = "agentAlerts"
        static let agentSounds = "agentSounds"
        static let agentActivity = "agentActivity"
        static let agentPermissions = "agentPermissions"
        static let agentCharacter = "agentCharacter"
        static let theme = "theme"
        static let screen = "screen"
        // Phase 3
        static let lockScreen = "lockScreen"
        static let lockScreenBottom = "lockScreenBottom"
        static let lockWeather = "lockWeather"
        static let lockBattery = "lockBattery"
        static let lockHeadphones = "lockHeadphones"
        static let lockFocus = "lockFocus"
        static let lockWordByWord = "lockWordByWord"
        // Phase 4
        static let portal = "portal"
        static let portalFolder = "portalFolder"
        static let notchlessPillVisible = "notchlessPillVisible"
        // Agenda et Rappels
        static let agenda = "agenda"
        static let meetingToasts = "meetingToasts"
        static let reminders = "reminders"
        static let remindersCount = "remindersCount"
        static let shelf = "shelf"
        static let expandedOrder = "expandedOrder"
        static let portalInIsland = "portalInIsland"
        static let callControls = "callControls"
        static let prompter = "prompter"
        static let gestures = "gestures"
        static let shortcuts = "shortcuts"
        static let shortcutsInIsland = "shortcutsInIsland"
        static let claudeUsage = "claudeUsage"
        static let claudeUsageAlerts = "claudeUsageAlerts"
        static let levelHUD = "levelHUD"
        static let keepAwakeButton = "keepAwakeButton"
        static let keepAwakeForAgents = "keepAwakeForAgents"
        static let systemStats = "systemStats"
        static let flightWeather = "flightWeather"
        static let wideLayout = "wideLayout"
        static let replaceSystemHUD = "replaceSystemHUD"
        static let onboardingDone = "onboardingDone"
        static let generalLayout = "generalLayout"
        static let quickAdd = "quickAdd"
        static let inboxList = "inboxList"
        static let clipboardHistory = "clipboardHistory"
        static let convertWheel = "convertWheel"
        static let prompterText = "prompterText"
        static let prompterSpeed = "prompterSpeed"
        static let prompterFontSize = "prompterFontSize"
    }

    enum Theme: String, CaseIterable, Identifiable {
        case glass, dark, light
        var id: String { rawValue }
        var label: String {
            switch self {
            case .glass: String(localized: "Verre (Liquid Glass)")
            case .dark: String(localized: "Sombre")
            case .light: String(localized: "Clair")
            }
        }
    }

    enum ScreenChoice: String, CaseIterable, Identifiable {
        case notch, main, mouse
        var id: String { rawValue }
        var label: String {
            switch self {
            case .notch: String(localized: "Écran avec encoche (sinon principal)")
            case .main: String(localized: "Écran principal")
            case .mouse: String(localized: "Écran sous la souris")
            }
        }
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.showMusic: true,
            Key.chargingToasts: true,
            Key.lowBatteryAlerts: true,
            Key.haptics: true,
            Key.hoverToOpen: true,
            Key.showMenuBarIcon: true,
            Key.lyrics: true,
            Key.lyricsInCompact: true,
            Key.weather: true,
            Key.weatherPlace: "Paris, Île-de-France, France",
            Key.weatherLatitude: 48.8534,
            Key.weatherLongitude: 2.3488,
            Key.audioDeviceToasts: true,
            Key.agentAlerts: true,
            Key.agentSounds: true,
            Key.agentActivity: true,
            Key.agentPermissions: true,
            Key.agentCharacter: true,
            Key.theme: Theme.dark.rawValue,
            Key.screen: ScreenChoice.notch.rawValue,
            Key.lockScreen: true,
            Key.lockScreenBottom: false,
            Key.lockWeather: true,
            Key.lockBattery: true,
            Key.lockHeadphones: true,
            Key.lockFocus: true,
            Key.lockWordByWord: true,
            Key.portal: true,
            Key.notchlessPillVisible: false,
            Key.agenda: true,
            Key.meetingToasts: true,
            Key.reminders: true,
            Key.remindersCount: 3,
            Key.shelf: true,
            Key.expandedOrder: ExpandedSection.serialize(ExpandedSection.defaultOrder),
            Key.portalInIsland: true,
            Key.callControls: true,
            Key.prompter: true,
            Key.gestures: true,
            Key.shortcuts: "",
            Key.shortcutsInIsland: true,
            Key.claudeUsage: true,
            Key.claudeUsageAlerts: true,
            Key.levelHUD: true,
            Key.keepAwakeButton: true,
            Key.keepAwakeForAgents: true,
            Key.systemStats: true,
            Key.flightWeather: true,
            Key.wideLayout: true,
            Key.replaceSystemHUD: true,
            Key.quickAdd: true,
            Key.inboxList: "",
            Key.clipboardHistory: true,
            Key.convertWheel: true,
            Key.prompterText: "",
            Key.prompterSpeed: PrompterClock.defaultSpeed,
            Key.prompterFontSize: 22.0,
        ])
    }

    private static var d: UserDefaults { .standard }
    static var showMusic: Bool { d.bool(forKey: Key.showMusic) }
    static var chargingToasts: Bool { d.bool(forKey: Key.chargingToasts) }
    static var lowBatteryAlerts: Bool { d.bool(forKey: Key.lowBatteryAlerts) }
    static var haptics: Bool { d.bool(forKey: Key.haptics) }
    static var hoverToOpen: Bool { d.bool(forKey: Key.hoverToOpen) }
    static var lyrics: Bool { d.bool(forKey: Key.lyrics) }
    static var lyricsInCompact: Bool { d.bool(forKey: Key.lyricsInCompact) }
    static var weather: Bool { d.bool(forKey: Key.weather) }
    static var weatherPlace: String { d.string(forKey: Key.weatherPlace) ?? "" }
    static var weatherCoordinates: (Double, Double) { (d.double(forKey: Key.weatherLatitude), d.double(forKey: Key.weatherLongitude)) }
    static var audioDeviceToasts: Bool { d.bool(forKey: Key.audioDeviceToasts) }
    static var agentAlerts: Bool { d.bool(forKey: Key.agentAlerts) }
    static var agentSounds: Bool { d.bool(forKey: Key.agentSounds) }
    static var agentActivity: Bool { d.bool(forKey: Key.agentActivity) }
    static var agentPermissions: Bool { d.bool(forKey: Key.agentPermissions) }
    static var agentCharacter: Bool { d.bool(forKey: Key.agentCharacter) }
    static var theme: Theme { Theme(rawValue: d.string(forKey: Key.theme) ?? "") ?? .dark }
    static var portal: Bool { d.bool(forKey: Key.portal) }
    static var notchlessPillVisible: Bool { d.bool(forKey: Key.notchlessPillVisible) }
    static var agenda: Bool { d.bool(forKey: Key.agenda) }
    static var meetingToasts: Bool { d.bool(forKey: Key.meetingToasts) }
    static var reminders: Bool { d.bool(forKey: Key.reminders) }
    static var shelf: Bool { d.bool(forKey: Key.shelf) }
    static var expandedOrder: String { d.string(forKey: Key.expandedOrder) ?? "" }
    static var portalInIsland: Bool { d.bool(forKey: Key.portalInIsland) }
    static var callControls: Bool { d.bool(forKey: Key.callControls) }
    static var prompter: Bool { d.bool(forKey: Key.prompter) }
    static var gestures: Bool { d.bool(forKey: Key.gestures) }
    static var shortcutsInIsland: Bool { d.bool(forKey: Key.shortcutsInIsland) }
    static var claudeUsage: Bool { d.bool(forKey: Key.claudeUsage) }
    static var claudeUsageAlerts: Bool { d.bool(forKey: Key.claudeUsageAlerts) }
    static var levelHUD: Bool { d.bool(forKey: Key.levelHUD) }
    static var keepAwakeButton: Bool { d.bool(forKey: Key.keepAwakeButton) }
    static var keepAwakeForAgents: Bool { d.bool(forKey: Key.keepAwakeForAgents) }
    static var systemStats: Bool { d.bool(forKey: Key.systemStats) }
    static var flightWeather: Bool { d.bool(forKey: Key.flightWeather) }
    static var wideLayout: Bool { d.bool(forKey: Key.wideLayout) }
    static var replaceSystemHUD: Bool { d.bool(forKey: Key.replaceSystemHUD) }
    /// Disposition du Général ; la première fois, reprise de l'ancien réglage par blocs.
    static var generalLayout: GeneralLayout {
        get {
            if let s = d.string(forKey: Key.generalLayout), let l = GeneralLayout(serialized: s) { return l }
            let order = ExpandedSection.order(from: d.string(forKey: Key.expandedOrder) ?? "")
            return GeneralLayout.migrated(order: order) { section in
                switch section {
                case .music: d.bool(forKey: Key.showMusic)
                case .agenda: d.bool(forKey: Key.agenda)
                case .reminders: d.bool(forKey: Key.reminders)
                case .flight: d.bool(forKey: Key.flightWeather)
                case .shortcuts: d.bool(forKey: Key.shortcutsInIsland)
                case .claudeUsage: d.bool(forKey: Key.claudeUsage)
                case .systemStats: d.bool(forKey: Key.systemStats)
                case .agents: d.bool(forKey: Key.agentActivity)
                case .shelf, .portal: false
                }
            }
        }
        set { d.set(newValue.serialized, forKey: Key.generalLayout) }
    }

    /// Vrai une fois l'accueil terminé : avant, aucune demande d'autorisation ne part toute seule.
    static var onboardingDone: Bool {
        get { d.bool(forKey: Key.onboardingDone) }
        set { d.set(newValue, forKey: Key.onboardingDone) }
    }
    static var quickAdd: Bool { d.bool(forKey: Key.quickAdd) }
    static var inboxList: String { d.string(forKey: Key.inboxList) ?? "" }
    static var clipboardHistory: Bool { d.bool(forKey: Key.clipboardHistory) }
    static var convertWheel: Bool { d.bool(forKey: Key.convertWheel) }
    static var shortcuts: [String] { IslandShortcuts.parse(d.string(forKey: Key.shortcuts) ?? "") }
    static var prompterText: String { d.string(forKey: Key.prompterText) ?? "" }
    static var prompterSpeed: Double {
        get { PrompterClock.clampSpeed(d.double(forKey: Key.prompterSpeed)) }
        set { d.set(newValue, forKey: Key.prompterSpeed) }
    }
    static var remindersCount: Int { min(5, max(1, d.integer(forKey: Key.remindersCount))) }
    static var lockScreen: Bool { d.bool(forKey: Key.lockScreen) }
    static var lockScreenBottom: Bool { d.bool(forKey: Key.lockScreenBottom) }
    static var screen: ScreenChoice { ScreenChoice(rawValue: d.string(forKey: Key.screen) ?? "") ?? .notch }
}

/// Lancement à l'ouverture de session via SMAppService (macOS 13+).
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Renvoie un message d'erreur lisible, ou nil si tout s'est bien passé.
    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
