import Foundation

/// Premier lancement, dans l'île : bienvenue, choix des fonctions, puis les autorisations dont elles ont besoin,
/// une par une avec leur raison, et la fin. Ne s'affiche qu'une fois.
public enum Onboarding {
    /// Fonctions proposées au premier lancement (chacune correspond à un ou plusieurs réglages de l'app).
    public enum Feature: String, CaseIterable, Identifiable, Sendable {
        case music, agenda, reminders, shelf, levels, claude, clipboard, quickAdd, weather, portal, prompter, callControls

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .music: String(localized: "Musique")
            case .agenda: String(localized: "Agenda")
            case .reminders: String(localized: "Rappels")
            case .shelf: String(localized: "Étagère")
            case .levels: String(localized: "Volume et luminosité")
            case .claude: String(localized: "Claude Code")
            case .clipboard: String(localized: "Presse-papiers")
            case .quickAdd: String(localized: "Ajout rapide")
            case .weather: String(localized: "Météo")
            case .portal: String(localized: "iPhone (Portal)")
            case .prompter: String(localized: "Prompteur")
            case .callControls: String(localized: "Micro et caméra")
            }
        }

        public var symbol: String {
            switch self {
            case .music: "music.note"
            case .agenda: "calendar"
            case .reminders: "checklist"
            case .shelf: "tray.full"
            case .levels: "speaker.wave.2"
            case .claude: "sparkles"
            case .clipboard: "doc.on.clipboard"
            case .quickAdd: "plus.circle"
            case .weather: "cloud.sun"
            case .portal: "iphone"
            case .prompter: "text.alignleft"
            case .callControls: "video"
            }
        }
    }

    /// Fonctions cochées d'office : l'essentiel, pour ne pas demander trop d'autorisations dès le départ.
    public static let essentials: Set<Feature> = [.music, .agenda, .reminders, .shelf, .levels]

    /// Autorisations de macOS que l'accueil demande, dans cet ordre.
    public enum Permission: String, CaseIterable, Sendable {
        case calendar, reminders, accessibility, focus

        public var title: String {
            switch self {
            case .calendar: String(localized: "Calendrier")
            case .reminders: String(localized: "Rappels")
            case .accessibility: String(localized: "Accessibilité")
            case .focus: String(localized: "Mode Concentration")
            }
        }

        public var reason: String {
            switch self {
            case .calendar: String(localized: "Pour ta prochaine réunion, le compte à rebours et le bouton « Rejoindre ». Ton agenda reste sur le Mac.")
            case .reminders: String(localized: "Pour tes rappels du jour et l'ajout rapide dans l'Inbox. Tes rappels restent sur le Mac.")
            case .accessibility: String(localized: "Pour remplacer la barre de volume et de luminosité de macOS par celle de Phare. Coche Phare dans la liste qui s'ouvre.")
            case .focus: String(localized: "Pour afficher une petite lune quand un mode Concentration est actif.")
            }
        }

        public var symbol: String {
            switch self {
            case .calendar: "calendar"
            case .reminders: "checklist"
            case .accessibility: "accessibility"
            case .focus: "moon.fill"
            }
        }
    }

    /// Autorisations utiles aux fonctions choisies. Le mode Concentration sert toujours (ligne d'état).
    public static func permissions(for features: Set<Feature>) -> [Permission] {
        Permission.allCases.filter { p in
            switch p {
            case .calendar: features.contains(.agenda)
            case .reminders: features.contains(.reminders) || features.contains(.quickAdd)
            case .accessibility: features.contains(.levels)
            case .focus: true
            }
        }
    }

    public enum Step: Hashable, Sendable {
        case welcome, features, permission(Permission), claudeCode, done
    }

    public static func steps(for features: Set<Feature>) -> [Step] {
        [.welcome, .features] + permissions(for: features).map { .permission($0) }
            + (features.contains(.claude) ? [.claudeCode] : []) + [.done]
    }
}
