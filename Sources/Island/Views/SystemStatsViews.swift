import IslandCore
import SwiftUI

/// Processeur, mémoire et réseau dans l'île ouverte.
struct SystemStatsRow: View {
    let stats: SystemStats?

    var body: some View {
        HStack(spacing: 16) {
            gauge(String(localized: "cpu"), String(localized: "Processeur"), stats?.cpu, tint: Self.tint(stats?.cpu ?? 0))
            gauge("memorychip", memoryHelp, stats?.memory, tint: Self.tint(stats?.pressure ?? .normal))
            HStack(spacing: 10) {
                rate(String(localized: "arrow.down"), stats?.download, help: String(localized: "Reçu"))
                rate(String(localized: "arrow.up"), stats?.upload, help: String(localized: "Envoyé"))
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11.5, weight: .medium, design: .rounded))
        .monospacedDigit()
    }

    private var memoryHelp: String {
        switch stats?.pressure ?? .normal {
        case .normal: String(localized: "Mémoire utilisée · pression normale (macOS remplit la mémoire exprès)")
        case .warning: String(localized: "Mémoire utilisée · pression élevée : le Mac compresse et échange")
        case .critical: String(localized: "Mémoire utilisée · pression critique : ferme des apps")
        }
    }

    private func gauge(_ symbol: String, _ help: String, _ value: Double?, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 16)
            Capsule().fill(.white.opacity(0.12))
                .frame(width: 46, height: 5)
                .overlay(alignment: .leading) {
                    Capsule().fill(tint).frame(width: 46 * (value ?? 0), height: 5)
                }
            Text(value.map { String(localized: "\(Int(($0 * 100).rounded())) %") } ?? "–")
                .foregroundStyle(.primary)
                .frame(width: 36, alignment: .leading)
        }
        .animation(.easeOut(duration: 0.4), value: value)
        .help(help)
    }

    private func rate(_ symbol: String, _ value: Double?, help: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .bold)).foregroundStyle(.secondary)
            Text(value.map { SystemStats.rateLabel($0) } ?? "–")
                .foregroundStyle(.secondary)
                .frame(minWidth: 58, alignment: .leading)
        }
        .help(help)
    }

    static func tint(_ value: Double) -> Color {
        value >= 0.9 ? .red : value >= 0.7 ? .orange : .green
    }

    static func tint(_ pressure: SystemStats.MemoryPressure) -> Color {
        switch pressure {
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        }
    }
}
