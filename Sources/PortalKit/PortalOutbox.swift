import Foundation

/// Envois du Mac vers l'iPhone. Une app iPhone ne peut pas écouter en arrière-plan : le Mac garde donc les envois
/// dans une boîte d'envoi, et l'iPhone les récupère quand l'app Portal s'ouvre (message `fetch`).
/// Chaque élément est un dossier `<id>/` qui contient `item.json` et le fichier (copie) ou `text.txt`.
public final class PortalOutbox: @unchecked Sendable {
    public struct Item: Equatable, Sendable, Identifiable {
        public enum Content: Equatable, Sendable {
            case file(URL)
            case text(String)
        }

        public let id: String
        public let name: String
        public let content: Content
        public let createdAt: Date
    }

    /// Un envoi non récupéré au bout d'une semaine est retiré.
    public static let lifetime: TimeInterval = 7 * 24 * 3600

    public let directory: URL
    private let lock = NSLock()
    private let fm = FileManager.default

    public init(directory: URL) {
        self.directory = directory
    }

    /// Met un fichier en attente (copie, rapide sur APFS). Renvoie l'élément créé.
    @discardableResult
    public func add(file url: URL) throws -> Item {
        try lock.withLock {
            let id = Self.newID()
            let folder = directory.appendingPathComponent(id, isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let name = PortalFileNames.sanitize(url.lastPathComponent)
            let copy = folder.appendingPathComponent(name)
            do {
                try fm.copyItem(at: url, to: copy)
                try writeMeta(["kind": "file", "name": name], in: folder)
            } catch {
                try? fm.removeItem(at: folder)
                throw error
            }
            return Item(id: id, name: name, content: .file(copy), createdAt: Date())
        }
    }

    @discardableResult
    public func add(text: String) throws -> Item {
        try lock.withLock {
            let id = Self.newID()
            let folder = directory.appendingPathComponent(id, isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: folder.appendingPathComponent("text.txt"), options: .atomic)
            let name = String(text.prefix(60))
            try writeMeta(["kind": "text", "name": name], in: folder)
            return Item(id: id, name: name, content: .text(text), createdAt: Date())
        }
    }

    /// Envois en attente, du plus ancien au plus récent. Retire au passage ceux qui ont expiré ou sont abîmés.
    public func pending(now: Date = Date()) -> [Item] {
        lock.withLock {
            let folders = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            var items: [Item] = []
            for folder in folders where !folder.lastPathComponent.hasPrefix(".") {
                guard let item = readItem(folder), now.timeIntervalSince(item.createdAt) < Self.lifetime else {
                    try? fm.removeItem(at: folder)
                    continue
                }
                items.append(item)
            }
            return items.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        }
    }

    /// L'iPhone a bien reçu l'élément : on le retire.
    public func markDelivered(id: String) {
        guard Self.isValidID(id) else { return }
        lock.withLock { try? fm.removeItem(at: directory.appendingPathComponent(id, isDirectory: true)) }
    }

    public func removeAll() {
        lock.withLock {
            for folder in (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
                try? fm.removeItem(at: folder)
            }
        }
    }

    // MARK: Fichiers

    private func writeMeta(_ meta: [String: Any], in folder: URL) throws {
        var meta = meta
        meta["createdAt"] = Date().timeIntervalSince1970
        let data = try JSONSerialization.data(withJSONObject: meta, options: [.sortedKeys])
        try data.write(to: folder.appendingPathComponent("item.json"), options: .atomic)
    }

    private func readItem(_ folder: URL) -> Item? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("item.json")),
              let meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let kind = meta["kind"] as? String, let name = meta["name"] as? String,
              let created = (meta["createdAt"] as? NSNumber)?.doubleValue else { return nil }
        let id = folder.lastPathComponent
        let createdAt = Date(timeIntervalSince1970: created)
        switch kind {
        case "file":
            let url = folder.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { return nil }
            return Item(id: id, name: name, content: .file(url), createdAt: createdAt)
        case "text":
            guard let text = try? String(contentsOf: folder.appendingPathComponent("text.txt"), encoding: .utf8) else { return nil }
            return Item(id: id, name: name, content: .text(text), createdAt: createdAt)
        default:
            return nil
        }
    }

    /// Identifiant triable par date ; seuls ces caractères sont acceptés dans un accusé de réception.
    static func newID() -> String {
        "\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(8))"
    }

    static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 64 && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } && !id.contains("..")
    }
}
