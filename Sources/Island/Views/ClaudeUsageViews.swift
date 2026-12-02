import IslandCore
import SwiftUI

/// Quota Claude dans l'île ouverte : fenêtre de 5 heures et de 7 jours, avec l'heure de remise à zéro.
struct ClaudeUsageRow: View {
    let usage: ClaudeUsage

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            HStack(spacing: 14) {
                Image(systemName: "gauge.with.dots.needle.50percent")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                if let w = usage.fiveHour { gauge("5 h", w, now: ctx.date) }
                if let w = usage.sevenDay { gauge("7 j", w, now: ctx.date) }
                Spacer(minLength: 0)
            }
        }
        .help(String(localized: "Quota de ton abonnement Claude, relevé par Claude Code \(usage.updatedAt.formatted(.relative(presentation: .named)))"))
    }

    private func gauge(_ label: String, _ window: ClaudeUsage.Window, now: Date) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary)
            Capsule().fill(.white.opacity(0.12))
                .frame(width: 54, height: 5)
                .overlay(alignment: .leading) {
                    Capsule().fill(Self.tint(window.percent)).frame(width: 54 * window.percent / 100, height: 5)
                }
            Text(String(localized: "\(Int(window.percent.rounded())) %"))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Self.tint(window.percent))
            Text(ClaudeUsage.resetLabel(window.resetsAt, now: now))
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
    }

    static func tint(_ percent: Double) -> Color {
        percent >= 95 ? .red : percent >= 80 ? .orange : percent >= 60 ? .yellow : .green
    }
}
