import AppKit
import IslandCore
import Observation
import SwiftUI

/// Roue de conversion : pendant qu'on fait glisser des fichiers (Finder, bureau…), un appui sur ⇧ ouvre une roue
/// de formats sous le pointeur ; lâcher sur une part convertit, lâcher au centre annule.
/// Sans autorisation d'accessibilité : Phare voit les clics (pas les touches tapées), le compteur et les types
/// du presse-papiers de glisser, et l'état des touches de modification, comme Swivel le décrit.
@MainActor
final class ConvertWheelController {
    private weak var model: IslandModel?
    private let state = WheelState()
    private lazy var panel = WheelPanel(state: state) { [weak self] files, target in self?.convert(files, to: target) }
    private var monitor: Any?
    private var timer: Timer?
    private var dragStartCount = 0
    private var fileDrag = false
    private var shiftWasDown = false
    private var shown = false

    init(model: IslandModel) {
        self.model = model
    }

    func start() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.arm() }
        }
    }

    /// Bouton de la souris enfoncé ailleurs : on regarde, tant qu'il reste enfoncé, si un glisser de fichiers démarre.
    private func arm() {
        guard Prefs.convertWheel else { return }
        dragStartCount = NSPasteboard(name: .drag).changeCount
        fileDrag = false
        shown = false
        // Une touche déjà enfoncée au début du glisser ne compte pas : seul un nouvel appui ouvre la roue.
        shiftWasDown = NSEvent.modifierFlags.contains(.shift)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.01
    }

    private func tick() {
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            timer?.invalidate()
            timer = nil
            // Le dépôt (s'il a eu lieu sur la roue) est traité avant ; on referme juste après.
            if shown { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.hide() } }
            return
        }
        let pb = NSPasteboard(name: .drag)
        if !fileDrag, pb.changeCount != dragStartCount, pb.types?.contains(.fileURL) == true {
            fileDrag = true
        }
        guard fileDrag else { return }
        let shift = NSEvent.modifierFlags.contains(.shift)
        if shift, !shiftWasDown, !shown { show() }
        shiftWasDown = shift
    }

    /// Aperçu de la roue sans glisser (commande de debug `wheel-demo:<chemin>`), survol de la part `hovered`.
    func demo(_ file: URL, hovered: Int?) {
        show(files: [file])
        state.hovered = hovered
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.hide() }
    }

    private func show() {
        let files = (NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        show(files: files)
    }

    private func show(files: [URL]) {
        guard !files.isEmpty else { return }
        let targets = Conversion.targets(forExtensions: files.map(\.pathExtension))
        state.files = files
        state.targets = targets
        state.hovered = nil
        shown = true
        panel.show(at: NSEvent.mouseLocation)
        if Prefs.haptics { Haptics.tap() }
        DebugLog.write("roue: \(files.count) fichier(s), \(targets.count) formats")
    }

    private func hide() {
        shown = false
        panel.orderOut(nil)
    }

    private func convert(_ files: [URL], to target: Conversion.Target) {
        hide()
        DebugLog.write("roue: conversion en \(target.label) de \(files.count) fichier(s)")
        model?.post(Toast(kind: .converting))
        Task {
            var made: [URL] = []
            var failure: String?
            for file in files {
                do { made += try await Converter.convert(file, to: target) } catch { failure = error.localizedDescription }
            }
            DebugLog.write("roue: \(made.count) fichier(s) créé(s)\(failure.map { ", erreur : \($0)" } ?? "")")
            if made.isEmpty {
                model?.post(Toast(kind: .convertFailed))
            } else {
                model?.post(Toast(kind: .converted(count: made.count)))
                // Les résultats rejoignent l'étagère : on les retrouve tout de suite.
                if Prefs.shelf { model?.addToShelf(made) }
            }
        }
    }
}

/// État de la roue, partagé avec la vue.
@MainActor
@Observable
final class WheelState {
    var files: [URL] = []
    var targets: [Conversion.Target] = []
    var hovered: Int?
}

/// Fenêtre transparente sous le pointeur, qui reçoit le dépôt.
final class WheelPanel: NSPanel {
    static let size: CGFloat = 300

    init(state: WheelState, onDrop: @escaping ([URL], Conversion.Target) -> Void) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.size, height: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        appearance = NSAppearance(named: .darkAqua)
        isOpaque = false
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let drop = WheelDropView(state: state, onDrop: onDrop)
        let host = NSHostingView(rootView: WheelView(state: state))
        host.frame = drop.bounds
        host.autoresizingMask = [.width, .height]
        drop.addSubview(host)
        contentView = drop
    }

    override var canBecomeKey: Bool { false }

    func show(at point: NSPoint) {
        setFrameOrigin(NSPoint(x: point.x - Self.size / 2, y: point.y - Self.size / 2))
        orderFrontRegardless()
    }
}

/// Reçoit le glisser : la part survolée suit le pointeur, le dépôt lance la conversion.
final class WheelDropView: NSView {
    private let state: WheelState
    private let onDrop: ([URL], Conversion.Target) -> Void

    init(state: WheelState, onDrop: @escaping ([URL], Conversion.Target) -> Void) {
        self.state = state
        self.onDrop = onDrop
        super.init(frame: NSRect(x: 0, y: 0, width: WheelPanel.size, height: WheelPanel.size))
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { nil }

    private func slice(_ info: NSDraggingInfo) -> Int? {
        let p = convert(info.draggingLocation, from: nil)
        return MainActor.assumeIsolated {
            Conversion.slice(dx: p.x - bounds.midX, dy: bounds.midY - p.y, count: state.targets.count)
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let s = slice(sender)
        MainActor.assumeIsolated { if state.hovered != s { state.hovered = s } }
        return s == nil ? [] : .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        MainActor.assumeIsolated { state.hovered = nil }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let s = slice(sender) else { return false }
        return MainActor.assumeIsolated {
            guard state.targets.indices.contains(s) else { return false }
            onDrop(state.files, state.targets[s])
            return true
        }
    }
}

/// Dessin de la roue : une part par format, la part survolée s'éclaire ; au centre, le fichier ou « Annuler ».
struct WheelView: View {
    let state: WheelState

    var body: some View {
        let count = max(state.targets.count, 1)
        let inner = CGFloat(Conversion.wheelInner), outer = CGFloat(Conversion.wheelOuter)
        ZStack {
            Circle().fill(.black.opacity(0.82)).frame(width: outer * 2, height: outer * 2)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            ForEach(Array(state.targets.enumerated()), id: \.element) { index, target in
                let hovered = state.hovered == index
                WheelSlice(index: index, count: count, inner: inner + 4, outer: outer - 4)
                    .fill(hovered ? Color.accentColor.opacity(0.9) : Color.white.opacity(0.07))
                let angle = Conversion.sliceCenterAngle(index, count: count)
                let r = (inner + outer) / 2
                VStack(spacing: 3) {
                    Image(systemName: target.symbol).font(.system(size: 15, weight: .semibold))
                    Text(target.label).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1)
                }
                .foregroundStyle(hovered ? .white : .white.opacity(0.85))
                .frame(width: 70)
                .offset(x: r * sin(angle), y: -r * cos(angle))
                .scaleEffect(hovered ? 1.08 : 1)
            }
            VStack(spacing: 2) {
                if state.targets.isEmpty {
                    Text("Aucune conversion").font(.system(size: 10.5, weight: .medium))
                } else if state.hovered == nil {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                    Text("Annuler").font(.system(size: 10, weight: .medium))
                } else {
                    Text(state.files.count > 1 ? String(localized: "\(state.files.count) fichiers") : state.files.first?.lastPathComponent ?? "")
                        .font(.system(size: 10, weight: .medium)).lineLimit(2).multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(.white.opacity(0.8))
            .frame(width: inner * 1.7)
        }
        .frame(width: WheelPanel.size, height: WheelPanel.size)
        .animation(.easeOut(duration: 0.12), value: state.hovered)
        .environment(\.colorScheme, .dark)
    }
}

/// Une part de couronne, centrée sur sa direction (0 = haut, sens horaire).
struct WheelSlice: Shape {
    let index: Int
    let count: Int
    let inner: CGFloat
    let outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let width = 2 * Double.pi / Double(count)
        let gap = count > 1 ? 0.03 : 0
        // Angles SwiftUI : 0 à droite, sens horaire (y vers le bas) ; « haut » = -π/2.
        let mid = Conversion.sliceCenterAngle(index, count: count) - .pi / 2
        let start = Angle(radians: mid - width / 2 + gap), end = Angle(radians: mid + width / 2 - gap)
        var p = Path()
        p.addArc(center: center, radius: outer, startAngle: start, endAngle: end, clockwise: false)
        p.addArc(center: center, radius: inner, startAngle: end, endAngle: start, clockwise: true)
        p.closeSubpath()
        return p
    }
}
