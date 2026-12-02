import AVKit
import AppKit
import IslandCore
import SwiftUI

struct StatusRow: View {
    var body: some View {
        HStack(spacing: 10) {
            StatusDateWeather()
            Spacer()
            StatusControls()
        }
    }
}

/// Moitié gauche de la ligne d'état : date et météo.
struct StatusDateWeather: View {
    @Environment(IslandModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 10) {
            // Date courte pour une île plus étroite ; la date complète en infobulle.
            Text(Date.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                .help(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
            if let w = model.weather {
                HStack(spacing: 4) {
                    Image(systemName: w.symbol)
                        // Les nuages « multicolores » sont blancs : illisibles sur le thème clair.
                        .symbolRenderingMode(colorScheme == .dark ? .multicolor : .hierarchical)
                    Text(String(localized: "\(Int(w.temperature.rounded()))°")).monospacedDigit()
                }
                .help("\(w.place) · \(w.label)" + (w.high.map { String(localized: " · max \(Int($0.rounded()))°") } ?? "")
                      + (w.low.map { String(localized: " · min \(Int($0.rounded()))°") } ?? ""))
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

/// Moitié droite de la ligne d'état : Concentration, boutons, sortie audio, batterie.
struct StatusControls: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            if model.isFocusActive {
                Image(systemName: "moon.fill").foregroundStyle(.indigo).help("Mode Concentration actif")
            }
            if Prefs.callControls {
                CallButtons()
            }
            // La tasse reste visible tant que le Mac est gardé éveillé (c'est un témoin) ; sinon, elle est dans « … ».
            if Prefs.keepAwakeButton, model.keepAwakeLevel != .off {
                KeepAwakeButton()
            }
            MoreMenu()
            OutputMenu()
            AirPlayButton().frame(width: 18, height: 18).help("AirPlay")
            if let b = model.battery {
                HStack(spacing: 4) {
                    Image(systemName: b.isCharging ? "battery.100percent.bolt" : batteryIcon(b.percent))
                        .foregroundStyle(b.percent <= 20 && !b.pluggedIn ? .red : .secondary)
                    Text("\(b.percent) %").monospacedDigit()
                }
                .fixedSize()
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
    }

    private func batteryIcon(_ p: Int) -> String {
        switch p {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}

/// Menu des sorties audio : la sortie courante est cochée, un clic change la sortie par défaut.
struct OutputMenu: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        Menu {
            ForEach(model.audio.devices) { device in
                Button {
                    model.selectOutput(device)
                } label: {
                    Label(device.name, systemImage: device.id == model.audio.currentID ? "checkmark" : device.symbol)
                }
            }
        } label: {
            Image(systemName: model.audio.current?.symbol ?? "speaker.wave.2.fill")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(model.audio.current.map { String(localized: "Sortie : \($0.name)") } ?? String(localized: "Sortie audio"))
    }
}

/// Bouton AirPlay système (liste les enceintes AirPlay / HomePod du réseau).
struct AirPlayButton: NSViewRepresentable {
    @Environment(IslandModel.self) private var model

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        model.airPlayButton = v
        v.isRoutePickerButtonBordered = false
        v.setRoutePickerButtonColor(.secondaryLabelColor, for: .normal)
        v.setRoutePickerButtonColor(.labelColor, for: .active)
        v.delegate = context.coordinator
        return v
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {}

    /// Dit à l'île qu'une popup AirPlay est ouverte : elle reste alors déployée.
    final class Coordinator: NSObject, AVRoutePickerViewDelegate {
        let model: IslandModel
        init(model: IslandModel) { self.model = model }

        func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {
            MainActor.assumeIsolated { model.beginPopup() }
        }

        func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) {
            MainActor.assumeIsolated { model.endPopup() }
        }
    }
}

/// Dernier fichier reçu par Portal : glisser vers le Finder ou une app, clic pour l'afficher dans le Finder.
struct PortalShelf: View {
    let item: PortalItem

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let t = item.thumbnail {
                    Image(nsImage: t).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: PortalService.symbol(for: item))
                }
            }
            .frame(width: 30, height: 30)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text("Reçu via Portal · glisser pour déplacer").font(.system(size: 10.5)).foregroundStyle(.secondary)
            }
            Spacer()
            if let url = item.url {
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.plain)
                .help("Afficher dans le Finder")
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.primary.opacity(0.08)))
        .onDrag {
            if let url = item.url { return NSItemProvider(contentsOf: url) ?? NSItemProvider() }
            return NSItemProvider()
        }
    }
}

/// « … » : les actions moins fréquentes, rangées pour que la barre du haut (et donc l'île) reste étroite.
struct MoreMenu: View {
    @Environment(IslandModel.self) private var model

    private var isEmpty: Bool {
        !Prefs.prompter && !Prefs.quickAdd && !Prefs.clipboardHistory && !Prefs.keepAwakeButton
    }

    var body: some View {
        if !isEmpty {
            Menu {
                if Prefs.quickAdd {
                    Button("Ajouter une tâche dans l'Inbox", systemImage: "plus.circle") { model.beginTextEntry(.inbox) }
                        .keyboardShortcut("i", modifiers: [.command, .option])
                }
                if Prefs.clipboardHistory {
                    Button("Historique du presse-papiers", systemImage: "doc.on.clipboard") { model.beginTextEntry(.clipboard) }
                        .keyboardShortcut("v", modifiers: [.command, .option])
                }
                if Prefs.prompter {
                    Button("Prompteur", systemImage: "text.aligncenter") { model.startPrompter() }
                }
                if Prefs.keepAwakeButton {
                    Menu("Garder le Mac éveillé", systemImage: "cup.and.saucer") {
                        Button("Jusqu'à ce que je l'arrête") { model.setKeepAwake(nil) }
                        ForEach(KeepAwake.durations.indices, id: \.self) { i in
                            let d = KeepAwake.durations[i]
                            Button(KeepAwake.durationLabel(d)) { model.setKeepAwake(d) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle").foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Plus d'actions")
        }
    }
}

