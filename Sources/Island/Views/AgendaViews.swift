import AppKit
import IslandCore
import SwiftUI

/// Réunion en cours ou suivante : titre, compte à rebours, et « Rejoindre » si un lien de visio est connu.
struct AgendaEventRow: View {
    let event: AgendaEvent

    var body: some View {
        // Le compte à rebours se met à jour chaque minute, même si rien d'autre ne change.
        TimelineView(.everyMinute) { context in
            let now = context.date
            let soon = event.start > now && event.start.timeIntervalSince(now) <= Agenda.announceLead
            HStack(spacing: 8) {
                Image(systemName: event.start <= now ? "calendar.badge.clock" : "calendar")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(soon ? .cyan : .secondary)
                    .frame(width: 18)
                Text(event.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(Agenda.countdown(to: event, now: now))
                    .font(.system(size: 12, weight: soon ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(soon ? .cyan : .secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                if let url = event.meetingURL {
                    Button("Rejoindre") { NSWorkspace.shared.open(url) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help(url.host ?? String(localized: "Visio"))
                }
            }
            .help(event.calendar.isEmpty ? event.title : "\(event.title) · \(event.calendar)")
        }
    }
}

/// Un rappel du jour : un clic sur le rond le coche dans l'app Rappels.
struct AgendaTaskRow: View {
    @Environment(IslandModel.self) private var model
    let task: AgendaTask
    @State private var checked = false

    var body: some View {
        let overdue = Agenda.isOverdue(task, now: Date())
        HStack(spacing: 8) {
            Button {
                checked = true
                // Laisse voir la coche avant que la ligne disparaisse.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.completeTask(task) }
            } label: {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(checked ? .green : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .frame(width: 18)
            .help("Marquer comme fait dans Rappels")
            Text(task.title)
                .font(.system(size: 12))
                .strikethrough(checked)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 6)
            Text(dueLabel(overdue: overdue))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(overdue ? .orange : .secondary)
                .lineLimit(1)
        }
        .help(task.list.isEmpty ? task.title : "\(task.title) · \(task.list)")
    }

    private func dueLabel(overdue: Bool) -> String {
        guard let due = task.due else { return "" }
        if task.hasTime && !Calendar.current.isDateInToday(due) || (!task.hasTime && overdue) {
            return overdue ? String(localized: "en retard") : ""
        }
        return task.hasTime ? due.formatted(date: .omitted, time: .shortened) : String(localized: "aujourd'hui")
    }
}
