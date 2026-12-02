import AppKit
import IslandCore
import PortalKit

/// Surveille le presse-papiers (lecture du compteur de changements deux fois par seconde, très légère) et garde
/// les 20 derniers éléments en mémoire. Jamais les copies marquées confidentielles ni celles des gestionnaires
/// de mots de passe. Rien n'est écrit sur le disque : l'historique disparaît en quittant Phare.
@MainActor
final class ClipboardProvider {
    private weak var model: IslandModel?
    private var history = ClipboardHistory()
    private var timer: Timer?
    private var lastChange = NSPasteboard.general.changeCount

    init(model: IslandModel) {
        self.model = model
        model.copyClipboardItem = { [weak self] item in self?.copy(item) }
        model.removeClipboardItem = { [weak self] item in self?.remove(item) }
        model.clearClipboardHistory = { [weak self] in self?.clear() }
        model.sendClipboardItemToPhone = { [weak self] item in self?.sendToPhone(item) }
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer?.tolerance = 0.25
    }

    private func check() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        guard Prefs.clipboardHistory else {
            if !history.items.isEmpty { clear() }
            return
        }
        let types = pb.types?.map(\.rawValue) ?? []
        let app = NSWorkspace.shared.frontmostApplication
        guard !ClipboardHistory.shouldIgnore(types: types, sourceBundleID: app?.bundleIdentifier) else { return }
        guard let content = Self.read(pb) else { return }
        history.add(ClipboardHistory.Item(content: content, copiedAt: Date(), source: app?.localizedName))
        publish()
    }

    private static func read(_ pb: NSPasteboard) -> ClipboardHistory.Item.Content? {
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return .files(urls.map(\.path))
        }
        if let png = pb.data(forType: .png) ?? pb.data(forType: .tiff).flatMap(pngData), let rep = NSBitmapImageRep(data: png) {
            return .image(png, width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        if let text = pb.string(forType: .string) { return .text(text) }
        return nil
    }

    private static func pngData(_ tiff: Data) -> Data? {
        NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    }

    private func publish() {
        guard let model else { return }
        model.clipboardItems = history.items
        // Vignettes décodées une seule fois.
        let ids = Set(history.items.map(\.id))
        model.clipboardThumbnails = model.clipboardThumbnails.filter { ids.contains($0.key) }
        for item in history.items where model.clipboardThumbnails[item.id] == nil {
            if case .image(let data, _, _) = item.content, let thumb = Self.thumbnail(data) {
                model.clipboardThumbnails[item.id] = thumb
            }
        }
    }

    private static func thumbnail(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 64,
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    /// Remet l'élément dans le presse-papiers (il remonte en tête de l'historique).
    private func copy(_ item: ClipboardHistory.Item) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.content {
        case .text(let s): pb.setString(s, forType: .string)
        case .image(let data, _, _): pb.setData(data, forType: .png)
        case .files(let paths): pb.writeObjects(paths.map { URL(fileURLWithPath: $0) as NSURL })
        }
        lastChange = pb.changeCount
        history.add(ClipboardHistory.Item(content: item.content, copiedAt: Date(), source: item.source))
        publish()
    }

    private func remove(_ item: ClipboardHistory.Item) {
        history.remove(id: item.id)
        publish()
    }

    private func clear() {
        history.removeAll()
        publish()
    }

    /// Envoie l'élément à l'iPhone par Portal (récupéré à l'ouverture de l'app).
    private func sendToPhone(_ item: ClipboardHistory.Item) {
        switch item.content {
        case .text(let s):
            if (try? PortalService.shared.outbox.add(text: s)) != nil { PortalService.shared.refreshPending() }
            model?.post(Toast(kind: .portalOutgoing(waiting: PortalService.shared.pendingForPhone)))
        case .files(let paths):
            PortalService.shared.sendToPhone(paths.map { URL(fileURLWithPath: $0) })
        case .image(let data, _, _):
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(String(localized: "Image copiée \(Int(Date().timeIntervalSince1970)).png"))
            if (try? data.write(to: url)) != nil { PortalService.shared.sendToPhone([url]) }
            try? FileManager.default.removeItem(at: url)
        }
    }
}
