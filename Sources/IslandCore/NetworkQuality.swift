import Foundation

/// Qualité du réseau en un mot, à la place des débits : d'après le signal Wi-Fi, ou le câble, ou l'absence de lien.
public enum NetworkQuality: String, Equatable, Sendable {
    case excellent, good, fair, poor, wired, offline

    /// - Parameters:
    ///   - connected: une route vers Internet existe.
    ///   - wired: elle passe par un câble (Ethernet, Thunderbolt).
    ///   - rssi: force du signal Wi-Fi en dBm (0 si inconnue).
    public init(connected: Bool, wired: Bool, rssi: Int) {
        if !connected { self = .offline; return }
        if wired { self = .wired; return }
        switch rssi {
        case -60...(-1): self = .excellent
        case -67 ..< -60: self = .good
        case -75 ..< -67: self = .fair
        case ..<(-75): self = .poor
        default: self = .good   // signal inconnu mais connecté
        }
    }

    public var label: String {
        switch self {
        case .excellent: String(localized: "Excellent")
        case .good: String(localized: "Bon")
        case .fair: String(localized: "Moyen")
        case .poor: String(localized: "Faible")
        case .wired: String(localized: "Filaire")
        case .offline: String(localized: "Hors ligne")
        }
    }

    /// Barres allumées sur 3 (comme l'icône Wi-Fi).
    public var bars: Int {
        switch self {
        case .excellent, .wired: 3
        case .good: 2
        case .fair, .poor: 1
        case .offline: 0
        }
    }
}
