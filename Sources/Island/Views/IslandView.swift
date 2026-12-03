import IslandCore
import SwiftUI

/// Racine SwiftUI : la forme (noire, claire ou en verre selon le thème), dimensionnée selon le mode, et son contenu.
struct IslandView: View {
    @Environment(IslandModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @AppStorage(Prefs.Key.theme) private var themeRaw = Prefs.Theme.dark.rawValue
    @AppStorage(Prefs.Key.wideLayout) private var wideLayout = true

    /// Ouverture : ressort souple, à peine élastique. Fermeture : plus courte et sans rebond, l'île rentre dans l'encoche.
    /// Façon Dynamic Phare : l'île jaillit de l'encoche avec un léger rebond, et y rentre vite, à peine élastique.
    private static let openSpring = Animation.spring(duration: 0.5, bounce: 0.26)
    private static let closeSpring = Animation.spring(duration: 0.36, bounce: 0.1)
    /// Changement de taille sans changer de mode (un bloc apparaît, une ligne de paroles) : doux et sans rebond.
    private static let resizeSpring = Animation.spring(response: 0.35, dampingFraction: 0.9)
    /// Apparition du contenu, une fois la forme lancée.
    private static let contentFade = Animation.easeOut(duration: 0.2)

    private var theme: Prefs.Theme { Prefs.Theme(rawValue: themeRaw) ?? .dark }
    private var modeSpring: Animation {
        switch model.mode {
        case .expanded, .prompter: Self.openSpring
        case .compact, .idle: Self.closeSpring
        }
    }

    var body: some View {
        let size = model.islandSize
        let expanded = model.mode == .expanded || model.mode == .prompter
        let shape = NotchShape(topRadius: Layout.topFlare, bottomRadius: expanded ? 30 : model.notch.height * 0.42)

        // Seule la forme change de taille image par image (peu coûteux) ; le contenu est mis en page une fois,
        // à sa taille finale, et apparaît en fondu. Le recalculer à chaque image faisait saccader l'animation.
        Color.clear
            .frame(width: size.width + 2 * Layout.topFlare, height: size.height)
            .background(alignment: .top) { background(shape: shape, expanded: expanded) }
            .overlay(alignment: .top) {
                content
                    .animation(Self.contentFade, value: model.mode)
                    .padding(.horizontal, Layout.topFlare)
                    .frame(width: size.width + 2 * Layout.topFlare, height: size.height, alignment: .top)
                    .animation(nil, value: size)
                    .environment(\.colorScheme, model.mode == .expanded && theme == .light ? .light : .dark)
            }
            .clipped()
        .contentShape(NotchShape(topRadius: Layout.topFlare, bottomRadius: 20))
        .onTapGesture {
            // Un clic sur le bouton AirPlay remonte jusqu'ici : sans ce garde-fou, il refermait l'île.
            // Prompteur : un clic met en pause ou reprend, l'île reste ouverte.
            if model.mode == .prompter {
                model.togglePrompterPause()
                return
            }
            if model.isExpanded, model.ignoresIslandTap {
                DebugLog.write("tap ignoré (AirPlay ou popup)")
                return
            }
            model.isExpanded.toggle()
            DebugLog.write("tap -> \(model.isExpanded ? "ouvre" : "ferme")")
            if model.isExpanded, Prefs.haptics { Haptics.tap() }
        }
        .onDrop(of: [.fileURL], isTargeted: Binding(
            get: { model.shelfTargeted },
            set: { model.shelfTargeted = Prefs.shelf && $0 }
        )) { providers in
            guard Prefs.shelf else { return false }
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async {
                        model.addToShelf([url])
                        model.isExpanded = true
                    }
                }
            }
            return true
        }
        .contextMenu {
            Button("Réglages…") {
                NSApp.activate()
                openSettings()
            }
            if AppUpdater.shared.isAvailable {
                Button("Rechercher les mises à jour…") { AppUpdater.shared.checkForUpdates() }
            }
            Divider()
            Button("Quitter Phare") { NSApp.terminate(nil) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { model.openSettingsWindow = { NSApp.activate(); openSettings() } }
        // Le modificateur le plus proche de la vue l'emporte : un changement de mode garde son propre ressort,
        // même si la taille change en même temps.
        .animation(.easeOut(duration: 0.18), value: model.levelHUD)
        .animation(Self.openSpring, value: model.toast)
        .animation(modeSpring, value: model.mode)
        .animation(Self.resizeSpring, value: size)
    }

    /// Au repos et en compact l'île reste noire pour se fondre dans l'encoche ; le thème s'applique à la vue ouverte.
    /// Le fond noir est une seule et même forme dans tous les états : elle suit l'animation de taille sans fondu
    /// enchaîné. Le verre et le thème clair se posent par-dessus quand l'île est ouverte.
    private func background(shape: NotchShape, expanded: Bool) -> some View {
        let themed = expanded && model.mode != .prompter && theme != .dark
        // Sans encoche, au repos : invisible, sauf au survol (on montre où cliquer). L'effacement attend que la
        // forme soit rentrée, sinon le contenu flotterait un instant sans fond pendant la fermeture.
        let hidden = model.mode == .idle && model.hidesWhenIdle && !model.isHovering
        // En verre, le noir s'efface une fois l'île ouverte : sinon le verre, posé dessus, ne laisse rien voir.
        let glassOpen = themed && theme == .glass
        return ZStack(alignment: .top) {
            shape.fill(.black)
                .opacity(glassOpen ? 0 : 1)
                .shadow(color: .black.opacity(expanded && !glassOpen ? 0.35 : 0), radius: 14, y: 6)
                .animation(glassOpen ? .easeOut(duration: 0.3).delay(0.08) : .easeOut(duration: 0.1), value: glassOpen)
            if themed { themedBackground(shape: shape).transition(.opacity) }
        }
        .opacity(hidden ? 0 : 1)
        .animation(hidden ? .easeOut(duration: 0.2).delay(0.28) : .easeOut(duration: 0.08), value: hidden)
    }

    @ViewBuilder
    private func themedBackground(shape: NotchShape) -> some View {
        switch theme {
        case .glass:
            // Liquid Glass d'Apple : le fond d'écran et les fenêtres transparaissent, flous et éclaircis.
            // Seule la bande de l'encoche reste noire, pour la rejoindre sans couture, puis s'efface vite.
            let band = model.notch.height / max(model.islandSize.height, 1)
            ZStack(alignment: .top) {
                // Verre clair : on voit davantage le fond, une ombre douce détache l'île du bureau.
                Color.clear
                    .glassEffect(.regular.tint(.black.opacity(0.06)), in: shape)
                    .shadow(color: .black.opacity(0.28), radius: 22, y: 10)
                // Liseré de lumière : la lumière accroche les bords, plus fort en bas et sur les côtés.
                shape.stroke(LinearGradient(stops: [.init(color: .white.opacity(0), location: 0),
                                                    .init(color: .white.opacity(0.10), location: band * 1.6),
                                                    .init(color: .white.opacity(0.28), location: 1)],
                                            startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
                // Reflet intérieur doux sous l'encoche, comme une lentille éclairée d'en haut.
                LinearGradient(stops: [.init(color: .white.opacity(0), location: band),
                                       .init(color: .white.opacity(0.07), location: band * 1.4),
                                       .init(color: .white.opacity(0), location: 0.7)],
                               startPoint: .top, endPoint: .bottom)
                    .clipShape(shape)
                    .allowsHitTesting(false)
                LinearGradient(stops: [.init(color: .black, location: 0),
                                       .init(color: .black, location: band * 0.75),
                                       .init(color: .black.opacity(0), location: min(1, band * 1.5))],
                               startPoint: .top, endPoint: .bottom)
                    .clipShape(shape)
            }
        case .light:
            ZStack(alignment: .top) {
                shape.fill(Color(white: 0.97))
                LinearGradient(colors: [.black, .black, Color(white: 0.97).opacity(0)], startPoint: .top,
                               endPoint: UnitPoint(x: 0.5, y: min(1, model.notch.height * 1.6 / max(model.islandSize.height, 1))))
                    .clipShape(shape)
            }
        case .dark:
            EmptyView()
        }
    }

    /// Le contenu de l'île ouverte arrive un peu après la forme, en fondu avec un léger zoom (transformation
    /// sur la carte graphique, sans nouvelle mise en page), et repart vite pour ne pas déborder pendant la fermeture.
    /// Le contenu sort du flou en grandissant depuis l'encoche, juste derrière la forme ; à la fermeture,
    /// il rétrécit et se brouille plus vite que la forme, qui l'avale.
    private static let openTransition = AnyTransition.asymmetric(
        insertion: AnyTransition(.blurReplace).combined(with: .scale(scale: 0.9, anchor: .top))
            .animation(.spring(duration: 0.42, bounce: 0.18).delay(0.06)),
        removal: AnyTransition(.blurReplace).combined(with: .scale(scale: 0.94, anchor: .top))
            .animation(.easeIn(duration: 0.14)))

    @ViewBuilder
    private var content: some View {
        switch model.mode {
        case .idle:
            Color.clear
        case .compact:
            if let toast = model.toast {
                ToastView(toast: toast, notchWidth: model.notch.width)
                    .frame(height: model.notch.height)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if let hud = model.levelHUD {
                CompactLevelView(hud: hud, notchWidth: model.notch.width, notchHeight: model.notch.height)
                    .transition(.opacity)
            } else if Prefs.callControls, model.callDevices.showsMutedInCompact {
                CompactMutedView(notchWidth: model.notch.width)
                    .frame(height: model.notch.height)
                    .transition(.opacity)
            } else if let np = model.nowPlaying {
                VStack(spacing: 0) {
                    CompactPlayerView(nowPlaying: np, notchWidth: model.notch.width)
                        .frame(height: model.notch.height)
                    if model.showsCompactLyrics, let lyrics = model.lyrics {
                        CompactLyricsLine(lyrics: lyrics, nowPlaying: np)
                            .frame(height: Layout.lyricLine - 4)
                            .padding(.horizontal, 14)
                            .transition(.opacity)
                    }
                }
                .transition(.opacity)
            }
        case .prompter:
            PrompterView()
                .padding(.top, model.notch.height + 2)
                .transition(Self.openTransition)
        case .expanded:
            if wideLayout || model.onboarding != nil {
                WideExpandedView()
                    .transition(Self.openTransition)
            } else {
                ExpandedView()
                    .padding(.top, model.notch.height + 4)
                    .transition(Self.openTransition)
            }
        }
    }
}

/// Pochette d'un côté de l'encoche, égaliseur animé de l'autre.
struct CompactPlayerView: View {
    let nowPlaying: NowPlaying
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ArtworkView(image: nowPlaying.artwork, size: 22, corner: 6)
                .frame(width: Layout.compactWing, alignment: .center)
            Spacer(minLength: notchWidth)
            MusicBars(color: nowPlaying.accent, isPlaying: nowPlaying.isPlaying)
                .frame(width: 22, height: 14)
                .frame(width: Layout.compactWing, alignment: .center)
        }
    }
}

/// Ligne de paroles courante, sous l'encoche.
struct CompactLyricsLine: View {
    let lyrics: Lyrics
    let nowPlaying: NowPlaying

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
            let idx = lyrics.lineIndex(at: nowPlaying.elapsed(at: ctx.date))
            let text = idx.map { lyrics.lines[$0].text } ?? ""
            Text(text.isEmpty ? "♪" : text)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundStyle(nowPlaying.accent)
                .lineLimit(1)
                .truncationMode(.tail)
                .id(idx ?? -1)
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                        removal: .move(edge: .top).combined(with: .opacity)))
                .animation(.easeOut(duration: 0.25), value: idx)
                .frame(maxWidth: .infinity)
        }
    }
}

struct ToastView: View {
    let toast: Toast
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: toast.id)
                .frame(width: Layout.compactWing)
            Spacer(minLength: notchWidth)
            Text(label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(tint)
                .frame(width: Layout.compactWing)
        }
    }

    private var icon: String {
        switch toast.kind {
        case .power(let plugged, _): plugged ? "bolt.fill" : "powerplug.portrait"
        case .lowBattery: "battery.25percent"
        case .audioDevice(_, let symbol, _): symbol
        case .portal(_, let symbol): symbol
        case .agent(.done): "checkmark.circle.fill"
        case .agent(.attention): "hand.raised.fill"
        case .meeting: "calendar"
        case .claudeUsage: "gauge.with.dots.needle.67percent"
        case .portalOutgoing: "iphone.and.arrow.forward"
        case .portalDelivered: "iphone"
        case .taskAdded: "checklist"
        case .taskFailed: "exclamationmark.triangle.fill"
        case .copied: "doc.on.clipboard.fill"
        case .converting: "arrow.triangle.2.circlepath"
        case .converted: "checkmark.circle.fill"
        case .convertFailed: "exclamationmark.triangle.fill"
        case .updateAvailable: "arrow.down.circle.fill"
        }
    }

    private var tint: Color {
        switch toast.kind {
        case .power(let plugged, _): plugged ? .green : .white
        case .lowBattery(let p): p <= 10 ? .red : .yellow
        case .audioDevice(_, _, let b): (b?.buds ?? 100) <= 20 ? .yellow : .white
        case .portal: .cyan
        case .agent(.done): .green
        case .agent(.attention): .orange
        case .meeting: .cyan
        case .claudeUsage(let p): p >= 95 ? .red : .orange
        case .portalOutgoing: .cyan
        case .portalDelivered: .green
        case .taskAdded: .orange
        case .taskFailed: .red
        case .copied: .cyan
        case .converting: .white
        case .converted: .green
        case .convertFailed: .red
        case .updateAvailable: .blue
        }
    }

    private var label: String {
        switch toast.kind {
        case .power(_, let p), .lowBattery(let p): "\(p) %"
        case .audioDevice(_, _, let b): b?.buds.map { "\($0) %" } ?? String(localized: "Connecté")
        case .portal: String(localized: "Reçu")
        case .agent(.done): String(localized: "Terminé")
        case .agent(.attention): String(localized: "Décision")
        case .meeting(let m): String(localized: "\(m) min")
        case .claudeUsage(let p): "\(p) %"
        case .portalOutgoing(let n): n > 1 ? String(localized: "\(n) en att.") : String(localized: "En attente")
        case .portalDelivered: String(localized: "Reçu")
        case .taskAdded: String(localized: "Ajoutée")
        case .taskFailed: String(localized: "Échec")
        case .copied: "Copié"
        case .converting: "…"
        case .converted(let n): n > 1 ? String(localized: "\(n) faits") : String(localized: "Converti")
        case .convertFailed: String(localized: "Échec")
        case .updateAvailable(let v): String(localized: "Phare \(v)")
        }
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.primary.opacity(0.12)
                    Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Quatre barres qui ondulent pendant la lecture, à plat en pause.
/// Animées par Core Animation (dans le serveur d'affichage) : quasiment aucun CPU pour l'app,
/// contrairement à une animation SwiftUI recalculée à chaque image.
struct MusicBars: NSViewRepresentable {
    let color: Color
    let isPlaying: Bool

    func makeNSView(context: Context) -> BarsView { BarsView() }

    func updateNSView(_ view: BarsView, context: Context) {
        view.update(color: NSColor(color).cgColor, playing: isPlaying)
    }

    final class BarsView: NSView {
        private let bars: [CALayer] = (0..<4).map { _ in CALayer() }
        private let durations: [CFTimeInterval] = [0.42, 0.55, 0.37, 0.5]
        private let peaks: [CGFloat] = [1.0, 0.75, 0.9, 0.65]
        private var playing: Bool?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            bars.forEach { layer?.addSublayer($0) }
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            let w: CGFloat = 3, gap: CGFloat = 2.5
            let total = 4 * w + 3 * gap
            for (i, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: w, height: bounds.height)
                bar.position = CGPoint(x: (bounds.width - total) / 2 + CGFloat(i) * (w + gap) + w / 2, y: bounds.midY)
                bar.cornerRadius = w / 2
            }
        }

        func update(color: CGColor, playing: Bool) {
            bars.forEach { $0.backgroundColor = color }
            guard playing != self.playing else { return }
            self.playing = playing
            for (i, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                if playing {
                    let a = CABasicAnimation(keyPath: "transform.scale.y")
                    a.fromValue = 0.3
                    a.toValue = peaks[i]
                    a.duration = durations[i]
                    a.autoreverses = true
                    a.repeatCount = .infinity
                    a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    bar.add(a, forKey: "bounce")
                } else {
                    bar.transform = CATransform3DMakeScale(1, 0.25, 1)
                }
            }
        }
    }
}

/// Volume ou luminosité : icône d'un côté de l'encoche, pourcentage de l'autre, barre de niveau dessous.
struct CompactLevelView: View {
    let hud: LevelHUD
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: hud.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: Layout.compactWing)
                Spacer(minLength: notchWidth)
                Text(hud.label)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .frame(width: Layout.compactWing)
            }
            .frame(height: notchHeight)
            GeometryReader { geo in
                Capsule().fill(.white.opacity(0.18))
                    .overlay(alignment: .leading) {
                        Capsule().fill(hud.muted ? Color.white.opacity(0.35) : .white)
                            .frame(width: max(6, geo.size.width * hud.level))
                    }
            }
            .frame(height: 5)
            .padding(.horizontal, 18)
            .padding(.top, 3)
        }
        // Ressort sans rebond : un appui suivant reprend le mouvement en cours au lieu de repartir de zéro.
        .animation(.smooth(duration: 0.24), value: hud.level)
    }
}
