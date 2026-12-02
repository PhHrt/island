import Foundation

/// Processeur, mémoire et réseau, calculés à partir de deux relevés successifs (compteurs cumulés du système).
public struct SystemStats: Equatable, Sendable {
    /// Charge du processeur, de 0 à 1.
    public var cpu: Double
    /// Mémoire utilisée (app, câblée, compressée), de 0 à 1.
    public var memory: Double
    /// Débit réseau en octets par seconde.
    public var download: Double
    public var upload: Double
    /// Pression mémoire selon macOS : c'est elle qui compte, pas le pourcentage (macOS remplit la mémoire exprès).
    public var pressure: MemoryPressure
    /// Qualité du réseau (signal Wi-Fi, câble ou hors ligne), affichée à la place des débits.
    public var network: NetworkQuality = .good

    public enum MemoryPressure: Equatable, Sendable {
        case normal, warning, critical

        /// Valeur de `kern.memorystatus_vm_pressure_level` : 1 normale, 2 avertissement, 4 critique.
        public init(level: Int) {
            switch level {
            case 4...: self = .critical
            case 2, 3: self = .warning
            default: self = .normal
            }
        }
    }

    public init(cpu: Double = 0, memory: Double = 0, download: Double = 0, upload: Double = 0,
                pressure: MemoryPressure = .normal) {
        self.cpu = cpu
        self.memory = memory
        self.download = download
        self.upload = upload
        self.pressure = pressure
    }

    /// Compteurs bruts lus à un instant donné.
    public struct Sample: Equatable, Sendable {
        /// Ticks du processeur : utilisateur, système, faible priorité, inactif (cumulés depuis le démarrage).
        public var user: UInt64, system: UInt64, nice: UInt64, idle: UInt64
        /// Octets reçus et envoyés par les interfaces réseau (hors boucle locale), cumulés.
        public var received: UInt64, sent: UInt64
        public var at: Date

        public init(user: UInt64, system: UInt64, nice: UInt64, idle: UInt64, received: UInt64, sent: UInt64, at: Date) {
            self.user = user; self.system = system; self.nice = nice; self.idle = idle
            self.received = received; self.sent = sent; self.at = at
        }
    }

    /// Charge du processeur entre deux relevés.
    public static func cpu(from a: Sample, to b: Sample) -> Double {
        let busy = Double(b.user &- a.user) + Double(b.system &- a.system) + Double(b.nice &- a.nice)
        let total = busy + Double(b.idle &- a.idle)
        guard total > 0, b.user >= a.user, b.idle >= a.idle else { return 0 }
        return min(max(busy / total, 0), 1)
    }

    /// Débits entre deux relevés ; un compteur qui repart à zéro (interface rebranchée) donne 0.
    public static func network(from a: Sample, to b: Sample) -> (download: Double, upload: Double) {
        let dt = b.at.timeIntervalSince(a.at)
        guard dt > 0 else { return (0, 0) }
        let down = b.received >= a.received ? Double(b.received - a.received) / dt : 0
        let up = b.sent >= a.sent ? Double(b.sent - a.sent) / dt : 0
        return (down, up)
    }

    /// Part de mémoire utilisée, comme « Mémoire utilisée » dans le Moniteur d'activité (app + câblée + compressée).
    public static func memory(appPages: UInt64, wiredPages: UInt64, compressedPages: UInt64,
                              pageSize: UInt64, physical: UInt64) -> Double {
        guard physical > 0 else { return 0 }
        let used = Double((appPages + wiredPages + compressedPages) * pageSize)
        return min(max(used / Double(physical), 0), 1)
    }

    /// « 0 o/s », « 840 Ko/s », « 1,2 Mo/s », « 12 Mo/s » ; en anglais « 1.2 MB/s ».
    public static func rateLabel(_ bytesPerSecond: Double, locale: Locale = .current) -> String {
        let french = locale.language.languageCode == .french
        let units = french ? ["o/s", "Ko/s", "Mo/s", "Go/s"] : ["B/s", "KB/s", "MB/s", "GB/s"]
        var value = max(bytesPerSecond, 0)
        var unit = 0
        while value >= 1000, unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        if unit == 0 || value >= 10 { return "\(Int(value.rounded())) \(units[unit])" }
        return value.formatted(.number.precision(.fractionLength(1)).locale(locale)) + " " + units[unit]
    }
}
