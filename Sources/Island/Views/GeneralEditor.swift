import IslandCore
import SwiftUI
import UniformTypeIdentifiers

/// Éditeur de la page Général, dans l'île (crayon) et dans les réglages : les colonnes de la page choisie tremblent,
/// ✕ les masque, on les glisse pour les réordonner ; un clic ouvre leur largeur, leur contenu et leur page.
struct GeneralEditor: View {
    @Environment(IslandModel.self) private var model
    /// Dans les réglages : pas de bouton « Terminé », pas de tremblement.
    var inSettings = false
    @State private var editPage = 0
    @State private var selected: GeneralColumn?
    @State private var wiggle = false

    private var layout: GeneralLayout { model.generalLayout }
    private var pageColumns: [GeneralLayout.Column] { layout.columns.filter { $0.page == editPage } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            // Dans les réglages, la fenêtre est plus étroite que l'île : les cartes défilent au lieu de l'élargir.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(pageColumns.enumerated()), id: \.element.id) { index, column in
                        card(column, index: index)
                    }
                    addTile
                }
                .padding(.top, 7).padding(.leading, 7)
            }
            .scrollDisabled(!inSettings)
            .frame(height: 72)
            .onDrop(of: [.plainText], delegate: ReorderDrop(model: model, target: nil, page: editPage))
            if let selected, let column = layout.columns.first(where: { $0.kind == selected }) {
                options(column)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: layout)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selected)
        .onAppear { if !inSettings { wiggle = true } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if !inSettings {
                Text("Modifier le Général").font(.system(size: 14, weight: .semibold))
                Text("Glisse pour réordonner · ✕ pour masquer · clic pour régler")
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach([0, 1], id: \.self) { page in
                    Button {
                        editPage = page
                        selected = nil
                    } label: {
                        Text(page == 0 ? "Page 1" : "Page 2")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(editPage == page ? .primary : .secondary)
                            .padding(.horizontal, 10).padding(.vertical, 3)
                            .background(.primary.opacity(editPage == page ? 0.14 : 0.04), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    // Déposer une colonne sur une page l'y envoie, à la fin.
                    .onDrop(of: [.plainText], delegate: ReorderDrop(model: model, target: nil, page: page))
                }
            }
            if !inSettings {
                Button("Terminé") {
                    model.editingGeneral = false
                }
                .buttonStyle(TintedGlassButtonStyle(tint: .accentColor))
            }
        }
    }

    private func card(_ column: GeneralLayout.Column, index: Int) -> some View {
        let isSelected = selected == column.kind
        return Button {
            selected = isSelected ? nil : column.kind
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: Self.symbol(column.kind)).font(.system(size: 11, weight: .semibold))
                    Text(column.kind.title).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                }
                Text(summary(column)).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(2)
            }
            .padding(8)
            .frame(width: max(118, CGFloat(column.points) * 0.72), height: 58, alignment: .topLeading)
            .background(.primary.opacity(isSelected ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(isSelected ? 0.9 : 0), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topLeading) {
            Button { model.generalLayout.hide(column.kind); if selected == column.kind { selected = nil } } label: {
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 17, height: 17).background(Circle().fill(Color(white: 0.4)))
            }
            .buttonStyle(.plain)
            .offset(x: -6, y: -6)
            .help(String(localized: "Masquer"))
        }
        // Tremblement léger, décalé d'une carte à l'autre, comme l'écran d'accueil de l'iPhone.
        .rotationEffect(.degrees(wiggle ? (index.isMultiple(of: 2) ? 0.9 : -0.9) : 0))
        .animation(wiggle ? .easeInOut(duration: 0.14).repeatForever(autoreverses: true).delay(Double(index) * 0.05) : .default,
                   value: wiggle)
        .onDrag { NSItemProvider(object: column.kind.rawValue as NSString) }
        .onDrop(of: [.plainText], delegate: ReorderDrop(model: model, target: column.kind, page: editPage))
    }

    private var addTile: some View {
        Menu {
            ForEach(layout.hidden) { kind in
                Button(kind.title) { model.generalLayout.add(kind, page: editPage) }
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "plus").font(.system(size: 13, weight: .semibold))
                Text("Ajouter").font(.system(size: 11))
            }
            .foregroundStyle(.secondary)
            .frame(width: 70, height: 58)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3])).foregroundStyle(.secondary.opacity(0.6)))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .disabled(layout.hidden.isEmpty)
        .opacity(layout.hidden.isEmpty ? 0.4 : 1)
    }

    /// Réglages d'une colonne : largeur, contenu, page, position.
    /// Réglages d'une colonne sur une ligne ; sur deux si la place manque (fenêtre des réglages).
    private func options(_ column: GeneralLayout.Column) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                Text(column.kind.title).font(.system(size: 12, weight: .semibold))
                widthChips(column)
                contentChips(column)
                Spacer(minLength: 0)
                pageButton(column)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 14) {
                    Text(column.kind.title).font(.system(size: 12, weight: .semibold))
                    widthChips(column)
                    Spacer(minLength: 0)
                    pageButton(column)
                }
                contentChips(column)
            }
            .padding(10)
        }
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func widthChips(_ column: GeneralLayout.Column) -> some View {
        chips(String(localized: "Largeur"), GeneralLayout.Width.allCases, isOn: { column.width == $0 }, label: \.label) { w in
            model.generalLayout.update(column.kind) { $0.width = w }
        }
    }

    @ViewBuilder
    private func contentChips(_ column: GeneralLayout.Column) -> some View {
        let available = GeneralLayout.availableContents(column.kind)
        if !available.isEmpty {
            chips(String(localized: "Contenu"), available, isOn: { column.shows($0) }, label: \.label) { c in
                model.generalLayout.update(column.kind) { col in
                    if col.contents.contains(c) { if col.contents.count > 1 { col.contents.remove(c) } }
                    else { col.contents.insert(c) }
                }
            }
        }
    }

    private func pageButton(_ column: GeneralLayout.Column) -> some View {
            Button {
                let other = column.page == 0 ? 1 : 0
                model.generalLayout.move(column.kind, before: nil, page: other)
                editPage = other
            } label: {
                Label(column.page == 0 ? "Vers la page 2" : "Vers la page 1",
                      systemImage: column.page == 0 ? "arrow.right" : "arrow.left")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
    }

    private func chips<T: Hashable>(_ title: String, _ values: [T], isOn: @escaping (T) -> Bool,
                                    label: KeyPath<T, String>, action: @escaping (T) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
            ForEach(values, id: \.self) { v in
                let on = isOn(v)
                Button { action(v) } label: {
                    Text(v[keyPath: label]).font(.system(size: 11, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? .primary : .secondary)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.primary.opacity(on ? 0.16 : 0.05), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func summary(_ c: GeneralLayout.Column) -> String {
        let contents = GeneralLayout.availableContents(c.kind).filter(c.shows).map(\.label)
        return ([c.width.label] + contents).joined(separator: " · ")
    }

    static func symbol(_ kind: GeneralColumn) -> String {
        switch kind {
        case .music: "music.note"
        case .today: "calendar"
        case .reminders: "checklist"
        case .shortcuts: "square.2.layers.3d"
        case .mac: "cpu"
        case .sessions: "sparkles"
        }
    }
}

/// Glisser-déposer d'une colonne : avant une autre colonne, ou à la fin d'une page.
private struct ReorderDrop: DropDelegate {
    let model: IslandModel
    let target: GeneralColumn?
    let page: Int

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String, let kind = GeneralColumn(rawValue: raw), kind != target else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        model.generalLayout.move(kind, before: target, page: page)
                    }
                }
            }
        }
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
}
