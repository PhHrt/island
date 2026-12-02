import IslandCore
import AppKit
import Observation
import SwiftUI

/// Fenêtre transparente, sans bordure et non activante, posée sur l'encoche.
/// Elle laisse passer la souris partout sauf sur la forme de l'île.
final class IslandPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(origin: .zero, size: Layout.panelSize),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
    }

    /// Vrai seulement pendant une saisie dans l'île (ajout rapide) : le reste du temps, l'île ne prend jamais
    /// le clavier. Fenêtre non activante : l'app au premier plan le reste, comme avec Spotlight.
    var acceptsKeyboard = false
    override var canBecomeKey: Bool { acceptsKeyboard }
    override var canBecomeMain: Bool { false }
}

/// Le premier clic agit directement (pas de clic « pour activer la fenêtre »).
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        // La fenêtre a une taille fixe : sans cela, SwiftUI recalcule les contraintes de taille de la fenêtre
        // à chaque image d'animation, pour rien.
        sizingOptions = []
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Place la fenêtre, suit la souris et ouvre / ferme l'île.
@MainActor
final class IslandPanelController {
    private let model: IslandModel
    private let panel = IslandPanel()
    private var monitors: [Any] = []
    private var hoverTask: Task<Void, Never>?
    private var collapseTask: Task<Void, Never>?
    private var swipe = IslandSwipe()
    /// App au premier plan avant une saisie dans l'île, à qui on rend le clavier ensuite.
    private var previousApp: NSRunningApplication?

    init(model: IslandModel) {
        self.model = model
        let root = IslandView().environment(model)
        panel.contentView = FirstMouseHostingView(rootView: root)
        applyAppearance()
        layout()
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }
        // Réglage « Écran » modifié -> on se replace.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.applyAppearance()
                guard let s = self.screen, s.frame != self.currentScreenFrame else { return }
                self.layout()
            }
        }
        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseMoved() }
        }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: handler) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { event in
            handler(event)
            return event
        }) {
            monitors.append(l)
        }
        followTextEntry()
        // Menus de l'app (menu de sortie audio = SwiftUI Menu, donc NSMenu) : l'île reste ouverte pendant qu'ils sont ouverts.
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.beginPopup() }
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.endPopup() }
        }
        // Clic hors de l'île ouverte -> on referme (sauf si une popup de l'île est ouverte : menu de sortie, AirPlay).
        if let c = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.model.isPopupOpen else { return }
                self.collapse(reason: "clic ailleurs")
            }
        }) {
            monitors.append(c)
        }
        // Molette et trackpad sur l'île : le prompteur avance ou recule à la main ; sinon, gestes à deux doigts
        // (gauche / droite : morceau suivant / précédent ; bas : ouvrir ; haut : fermer).
        if let s = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel], handler: { [weak self] event in
            let precise = event.hasPreciseScrollingDeltas
            let delta = precise ? event.scrollingDeltaY : event.scrollingDeltaY * 12
            let finger = IslandSwipe.fingerDelta(scrollX: event.scrollingDeltaX, scrollY: event.scrollingDeltaY,
                                                 natural: event.isDirectionInvertedFromDevice)
            // L'inertie après le lever des doigts n'a pas de phase : elle n'est pas un geste.
            let phase: IslandSwipe.Phase? = event.phase.contains(.began) ? .began
                : (event.phase.contains(.ended) || event.phase.contains(.cancelled)) ? .ended
                : event.phase.contains(.changed) ? .changed : nil
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.islandRect().contains(NSEvent.mouseLocation) else { return false }
                if self.model.mode == .prompter {
                    self.model.nudgePrompter(by: -delta)
                    return true
                }
                guard Prefs.gestures, precise, let phase else { return false }
                let direction = self.swipe.feed(dx: finger.dx, dy: finger.dy, phase: phase)
                // Île large ouverte : hors de la musique, le glisser horizontal fait suivre la page aux doigts.
                let paging = self.model.isExpanded && Prefs.wideLayout && self.pageGesture(dx: finger.dx, dy: finger.dy, phase: phase)
                if let direction, !(paging && (direction == .left || direction == .right)) {
                    self.handle(direction)
                }
                return true
            }
            return consumed ? nil : event
        }) {
            monitors.append(s)
        }
    }

    /// L'île est sombre (verre fumé ou noir) quel que soit le thème de macOS : en thème clair, le verre devenait
    /// clair sous un texte blanc, illisible. Seule la matière « Clair » prend l'apparence claire.
    private func applyAppearance() {
        let light = Prefs.Theme(rawValue: UserDefaults.standard.string(forKey: Prefs.Key.theme) ?? "") == .light
        let wanted = NSAppearance(named: light ? .aqua : .darkAqua)
        if panel.appearance?.name != wanted?.name { panel.appearance = wanted }
    }

    private var screen: NSScreen? { IslandScreens.current }
    private var currentScreenFrame: NSRect = .zero

    func layout() {
        guard let screen else { return }
        currentScreenFrame = screen.frame
        model.notch = NotchMetrics.of(screen)
        model.screenWidth = screen.frame.width
        let size = CGSize(width: min(Layout.panelSize.width, screen.frame.width), height: Layout.panelSize.height)
        let origin = NSPoint(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    /// Rectangle (coordonnées écran) occupé par l'île dans son état courant, avec une petite marge.
    private func islandRect() -> NSRect {
        let size = model.islandSize
        let state: IslandHitArea.State = switch model.mode {
        case .expanded, .prompter: .expanded
        case .compact: .compact
        case .idle: .idle
        }
        return IslandHitArea.rect(screen: currentScreenFrame, width: size.width + 2 * Layout.topFlare,
                                  height: size.height, state: state)
    }

    func toggle() {
        model.isExpanded ? collapse(reason: "toggle") : expand()
    }

    /// Suit `model.textEntry` : la fenêtre prend le clavier pendant une saisie, le rend ensuite.
    private func followTextEntry() {
        let entry = withObservationTracking { model.textEntry } onChange: { [weak self] in
            DispatchQueue.main.async { self?.followTextEntry() }
        }
        if entry != nil {
            guard !panel.acceptsKeyboard else { return }
            // Le clavier va à l'app active : Phare passe au premier plan le temps de la saisie (comme Spotlight),
            // puis rend la main à l'app d'avant.
            let front = NSWorkspace.shared.frontmostApplication
            previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
            panel.acceptsKeyboard = true
            panel.ignoresMouseEvents = false
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
        } else if panel.acceptsKeyboard {
            panel.acceptsKeyboard = false
            panel.resignKey()
            panel.orderFrontRegardless()
            if let previousApp, !previousApp.isTerminated {
                previousApp.activate()
            } else {
                NSApp.deactivate()
            }
            previousApp = nil
        }
    }

    func expand() {
        guard !model.isExpanded, !model.prompterOn else { return }
        hoverTask?.cancel()
        model.isExpanded = true
        if Prefs.haptics { Haptics.tap() }
    }

    /// Glisser de page en cours : déplacement cumulé, axe choisi au début, dernier pas (pour l'élan), et s'il a
    /// commencé sur la musique (alors c'est un changement de morceau, pas de page).
    private var pageDrag: (dx: Double, dy: Double, horizontal: Bool?, last: Double, overMusic: Bool)?

    /// Suit le glisser de page ; renvoie faux s'il a commencé sur la musique.
    private func pageGesture(dx: Double, dy: Double, phase: IslandSwipe.Phase) -> Bool {
        if phase == .began || pageDrag == nil {
            pageDrag = (0, 0, nil, 0, isPointerOverMusic())
        }
        guard var d = pageDrag else { return false }
        if d.overMusic {
            if phase == .ended { pageDrag = nil }
            return false
        }
        d.dx += dx
        d.dy += dy
        if dx != 0 { d.last = dx }
        if d.horizontal == nil, max(abs(d.dx), abs(d.dy)) > 6 { d.horizontal = abs(d.dx) >= abs(d.dy) }
        let pages = model.pages, current = model.currentPage
        if d.horizontal == true {
            // Au bout de la rangée, la page résiste (élastique) au lieu de suivre.
            let target = IslandPages.neighbor(of: current, step: d.dx < 0 ? 1 : -1, in: pages)
            model.pageDrag = CGFloat(target == current ? d.dx * 0.25 : d.dx)
        }
        if phase == .ended {
            var step = 0
            if d.horizontal == true {
                if d.dx < -56 || (d.dx < -18 && d.last < -10) { step = 1 }
                if d.dx > 56 || (d.dx > 18 && d.last > 10) { step = -1 }
            }
            let target = IslandPages.neighbor(of: current, step: step, in: pages)
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                model.pageDrag = 0
                if target != current { model.showPage(target) }
            }
            if target != current, Prefs.haptics { Haptics.tap() }
            pageDrag = nil
        } else {
            pageDrag = d
        }
        return true
    }

    /// Le pointeur est-il sur la colonne de musique ? (cadre publié par la vue, origine en haut à gauche)
    private func isPointerOverMusic() -> Bool {
        let frame = model.musicFrame
        guard !frame.isEmpty else { return false }
        let p = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
        return frame.insetBy(dx: -8, dy: -8).contains(CGPoint(x: p.x, y: panel.frame.height - p.y))
    }

    /// Geste à deux doigts reconnu sur l'île.
    private func handle(_ direction: IslandSwipe.Direction) {
        DebugLog.write("geste: \(direction)")
        switch direction {
        case .left, .right:
            guard Prefs.showMusic, model.nowPlaying != nil else { return }
            model.sendCommand(direction == .left ? .next : .prev)
        case .down:
            if model.isExpanded { return }
            expand()
            return // expand() a déjà son retour haptique
        case .up:
            guard model.isExpanded else { return }
            collapse(reason: "geste")
        }
        if Prefs.haptics { Haptics.tap() }
    }

    var windowNumber: Int { panel.windowNumber }

    func collapse(reason: String) {
        guard model.isExpanded, !model.debugHold, model.onboarding == nil, !model.editingGeneral else { return }
        DebugLog.write("collapse: \(reason)")
        model.isExpanded = false
    }

    private func mouseMoved() {
        if Prefs.screen == .mouse, !model.isExpanded, let s = screen, s.frame != currentScreenFrame {
            layout()
        }
        let inside = islandRect().contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !inside
        guard inside != model.isHovering else { return }
        if !inside, model.isPopupOpen { return } // on reste ouvert tant que la popup est là
        if !inside, model.textEntry != nil { return } // pas de fermeture en pleine saisie
        model.isHovering = inside

        if inside {
            collapseTask?.cancel()
            if Prefs.hoverToOpen {
                hoverTask?.cancel()
                hoverTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(280))
                    guard !Task.isCancelled else { return }
                    self?.expand()
                }
            }
        } else {
            hoverTask?.cancel()
            collapseTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                self?.collapse(reason: "souris sortie")
            }
        }
    }
}
