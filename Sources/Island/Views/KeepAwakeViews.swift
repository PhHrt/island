import IslandCore
import SwiftUI

/// Tasse de la ligne d'état : un clic garde le Mac éveillé (ou arrête) ; clic droit pour une durée.
/// Orange : éveil demandé à la main ; bleue : une session Claude Code travaille.
struct KeepAwakeButton: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        let level = model.keepAwakeLevel
        Button {
            model.keepAwakeManual ? model.stopKeepAwake() : model.setKeepAwake(nil)
        } label: {
            Image(systemName: level == .off ? "cup.and.saucer" : "cup.and.saucer.fill")
                .foregroundStyle(model.keepAwakeManual ? .orange : (level == .system ? .cyan : .secondary))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .contextMenu {
            ForEach(KeepAwake.durations.indices, id: \.self) { i in
                let d = KeepAwake.durations[i]
                Button(KeepAwake.durationLabel(d)) { model.setKeepAwake(d) }
            }
            if model.keepAwakeManual {
                Divider()
                Button("Laisser le Mac se mettre en veille") { model.stopKeepAwake() }
            }
        }
        .help(help)
    }

    private var help: String {
        if model.keepAwakeManual {
            if let until = model.keepAwakeUntil {
                return String(localized: "Mac et écran gardés éveillés encore \(KeepAwake.remainingLabel(until: until, now: Date())) · clic pour arrêter")
            }
            return String(localized: "Mac et écran gardés éveillés · clic pour arrêter, clic droit pour une durée")
        }
        if model.keepAwakeLevel == .system {
            return String(localized: "Une session Claude Code travaille : le Mac ne se met pas en veille · clic pour garder aussi l'écran allumé")
        }
        return String(localized: "Garder le Mac éveillé · clic droit pour une durée")
    }
}
