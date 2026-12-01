import IslandCore
import SwiftUI

/// Historique du presse-papiers dans l'île : recherche, ↑ ↓ pour choisir, Entrée ou clic pour recopier.
struct ClipboardPanel: View {
    @Environment(IslandModel.self) private var model
    @State private var query = ""
    @State private var selection = 0
    @FocusState private var focused: Bool

    private var results: [ClipboardHistory.Item] {
        ClipboardHistory(items: model.clipboardItems).search(query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).frame(width: 18)
                TextField("Rechercher dans le presse-papiers", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium))
                    .focused($focused)
                    .onSubmit { pick(selection) }
                    .onExitCommand { model.endTextEntry() }
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onChange(of: query) { _, _ in selection = 0 }
                if !model.clipboardItems.isEmpty {
                    Button("Tout effacer") { model.clearClipboardHistory() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            if results.isEmpty {
                Text(model.clipboardItems.isEmpty ? "Rien de copié depuis le lancement d'Island." : "Aucun résultat.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                ClipboardRow(item: item, selected: index == selection) { pick(index) }
                                    .id(item.id)
                            }
                        }
                    }
                    .onChange(of: selection) { _, i in
                        if results.indices.contains(i) { withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(results[i].id) } }
                    }
                }
            }
        }
        .frame(height: Layout.clipboardPanel - 10)
        .onAppear { DispatchQueue.main.async { focused = true } }
    }

    private func move(_ delta: Int) {
        guard !results.isEmpty else { return }
        selection = min(max(selection + delta, 0), results.count - 1)
    }

    private func pick(_ index: Int) {
        guard results.indices.contains(index) else { return }
        model.copyClipboardItem(results[index])
        if Prefs.haptics { Haptics.tap() }
        model.post(Toast(kind: .copied))
        model.endTextEntry()
        model.isExpanded = false
    }
}

struct ClipboardRow: View {
    @Environment(IslandModel.self) private var model
    let item: ClipboardHistory.Item
    let selected: Bool
    let pick: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.preview).font(.system(size: 12.5, weight: .medium)).lineLimit(1).truncationMode(.tail)
                Text([ClipboardHistory.ageLabel(item.copiedAt, now: Date()), item.source].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 10.5)).foregroundStyle(.tertiary).lineLimit(1)
            }
            Spacer(minLength: 6)
            if hovering || selected {
                if Prefs.portal {
                    Button { model.sendClipboardItemToPhone(item) } label: { Image(systemName: "iphone.and.arrow.forward") }
                        .help("Envoyer à l'iPhone (Portal)")
                }
                Button { model.removeClipboardItem(item) } label: { Image(systemName: "xmark") }
                    .help("Retirer de l'historique")
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(height: Layout.clipboardRow)
        .background(.white.opacity(selected ? 0.14 : (hovering ? 0.08 : 0)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(perform: pick)
        .onHover { hovering = $0 }
        .help("Clic : recopier")
    }

    @ViewBuilder
    private var icon: some View {
        switch item.content {
        case .text:
            Image(systemName: "text.alignleft").foregroundStyle(.secondary)
        case .files:
            Image(systemName: "doc.on.doc").foregroundStyle(.cyan)
        case .image:
            if let thumb = model.clipboardThumbnails[item.id] {
                Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fill)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
    }
}

/// Bouton de la ligne d'état qui ouvre l'historique du presse-papiers.
struct ClipboardButton: View {
    @Environment(IslandModel.self) private var model

    var body: some View {
        Button { model.beginTextEntry(.clipboard) } label: {
            Image(systemName: "doc.on.clipboard").foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help("Historique du presse-papiers (⌥⌘V)")
    }
}
