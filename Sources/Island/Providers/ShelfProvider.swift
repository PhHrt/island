import AppKit
import IslandCore

/// Étagère de l'île : fichiers déposés sur l'île, gardés par leur chemin (pas de copie) dans
/// ~/Library/Application Support/Island/shelf.json, et envoyables en AirDrop.
@MainActor
final class ShelfProvider: NSObject, NSSharingServiceDelegate {
    private let model: IslandModel
    private var shelf = Shelf()
    private var timer: Timer?

    private static var storeURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Island/shelf.json")
    }

    init(model: IslandModel) {
        self.model = model
        super.init()
        model.addToShelf = { [weak self] urls in self?.add(urls) }
        model.removeFromShelf = { [weak self] item in self?.remove(item) }
        model.clearShelf = { [weak self] in self?.clear() }
        model.airDropShelf = { [weak self] in self?.airDrop() }
        model.sendShelfToPhone = { [weak self] in
            guard let self else { return }
            PortalService.shared.sendToPhone(self.shelf.items.map(\.url))
        }
    }

    func start() {
        if let data = try? Data(contentsOf: Self.storeURL) { shelf = Shelf.decode(data) }
        prune()
        publish()
        // Un fichier supprimé ou déplacé dans le Finder disparaît de l'étagère.
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.prune() else { return }
                self.save()
                self.publish()
            }
        }
        timer?.tolerance = 5
    }

    private func add(_ urls: [URL]) {
        guard Prefs.shelf else { return }
        let paths = urls.filter(\.isFileURL).map(\.path)
        guard shelf.add(paths: paths, now: Date()) > 0 else { return }
        DebugLog.write("étagère: \(paths.count) fichier(s) ajouté(s)")
        if Prefs.haptics { Haptics.tap() }
        commit()
    }

    private func remove(_ item: ShelfItem) {
        shelf.remove(id: item.id)
        commit()
    }

    private func clear() {
        shelf.removeAll()
        commit()
    }

    @discardableResult
    private func prune() -> Bool {
        shelf.prune { FileManager.default.fileExists(atPath: $0) }
    }

    private func commit() {
        save()
        publish()
    }

    private func publish() {
        if model.shelfItems != shelf.items { model.shelfItems = shelf.items }
    }

    private func save() {
        guard let data = shelf.encoded() else { return }
        try? FileManager.default.createDirectory(at: Self.storeURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: Self.storeURL, options: .atomic)
    }

    // MARK: AirDrop

    private func airDrop() {
        let urls = shelf.items.map(\.url)
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop),
              service.canPerform(withItems: urls) else {
            DebugLog.write("étagère: AirDrop indisponible")
            return
        }
        service.delegate = self
        // La fenêtre AirDrop est une popup : l'île reste ouverte tant qu'elle est affichée.
        model.beginPopup()
        NSApp.activate()
        service.perform(withItems: urls)
        DebugLog.write("étagère: AirDrop de \(urls.count) fichier(s)")
    }

    nonisolated func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        MainActor.assumeIsolated { model.endPopup() }
    }

    nonisolated func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
        MainActor.assumeIsolated {
            DebugLog.write("étagère: AirDrop annulé ou en échec")
            model.endPopup()
        }
    }
}
