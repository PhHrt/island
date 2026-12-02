import IslandCore
import SwiftUI

/// Champ d'ajout rapide dans l'Inbox de Rappels. Entrée ajoute, Échap annule. La date éventuelle
/// (« demain à 14h ») est reconnue et affichée avant l'envoi.
struct QuickAddRow: View {
    @Environment(IslandModel.self) private var model
    @State private var text = ""
    @FocusState private var focused: Bool

    private var parsed: QuickTask? { QuickTask.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(.orange).frame(width: 18)
                TextField("Nouvelle tâche pour l'Inbox (ex. « Appeler Marie demain à 14h »)", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium))
                    .focused($focused)
                    .onSubmit(add)
                    .onExitCommand { model.endTextEntry() }
                Button(action: add) {
                    Image(systemName: "return").font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(text.isEmpty ? .tertiary : .secondary)
                .disabled(text.isEmpty)
                .help("Ajouter (Entrée) · Échap pour annuler")
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(hint)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .padding(.leading, 36)
                .lineLimit(1)
        }
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    private var hint: String {
        guard let task = parsed, let due = task.due else { return String(localized: "Sans date : rangée dans l'Inbox · Échap pour annuler") }
        let style: Date.FormatStyle = task.hasTime
            ? .dateTime.weekday(.wide).day().month(.wide).hour().minute()
            : .dateTime.weekday(.wide).day().month(.wide)
        return String(localized: "« \(task.title) » · échéance \(due.formatted(style))")
    }

    private func add() {
        guard let task = parsed else { return }
        if model.addInboxTask(task) {
            if Prefs.haptics { Haptics.tap() }
            model.post(Toast(kind: .taskAdded))
            text = ""
            model.endTextEntry()
            model.isExpanded = false
        } else {
            model.post(Toast(kind: .taskFailed))
        }
    }
}

/// Bouton de la ligne d'état qui ouvre l'ajout rapide.
struct QuickAddButton: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        Button { model.beginTextEntry(.inbox) } label: {
            Image(systemName: "plus.circle").foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help("Ajouter une tâche dans l'Inbox (⌥⌘I)")
    }
}
