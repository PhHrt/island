import IslandCore
import SwiftUI

/// Ligne de boutons des raccourcis Apple choisis dans les réglages.
struct ShortcutsRow: View {
    @Environment(IslandModel.self) private var model
    @AppStorage(Prefs.Key.shortcuts) private var stored = ""

    var body: some View {
        HStack(spacing: 6) {
            ForEach(IslandShortcuts.parse(stored), id: \.self) { name in
                ShortcutButton(name: name, state: model.shortcutStates[name]) { model.runShortcut(name) }
            }
        }
        .frame(height: Layout.shortcutsRow - 8)
    }
}

struct ShortcutButton: View {
    let name: String
    let state: ShortcutRunState?
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            HStack(spacing: 6) {
                icon.frame(width: 16)
                Text(name).font(.system(size: 11.5, weight: .medium)).lineLimit(1).truncationMode(.tail)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state == .running)
        .help(help)
    }

    @ViewBuilder
    private var icon: some View {
        switch state {
        case .running:
            ProgressView().controlSize(.mini)
        case .succeeded:
            Image(systemName: "checkmark").foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case nil:
            Image(systemName: IslandShortcuts.symbol(for: name)).foregroundStyle(.secondary)
        }
    }

    private var help: String {
        switch state {
        case .running: String(localized: "« \(name) » en cours…")
        case .succeeded: String(localized: "« \(name) » terminé")
        case .failed(let message): "« \(name) » : \(message)"
        case nil: String(localized: "Lancer « \(name) »")
        }
    }
}
