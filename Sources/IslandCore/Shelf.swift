import Foundation

/// Un fichier posé sur l'étagère de l'île. L'étagère garde le chemin du fichier, pas une copie :
/// le fichier reste où il est, et disparaît de l'étagère s'il est supprimé ou déplacé.
public struct ShelfItem: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let path: String
    public let addedAt: Date

    public init(id: UUID = UUID(), path: String, addedAt: Date) {
        self.id = id
        self.path = path
        self.addedAt = addedAt
    }

    public var url: URL { URL(fileURLWithPath: path) }
    public var name: String { url.lastPathComponent }
}

/// Contenu de l'étagère : les ajouts les plus récents d'abord, sans doublon, 20 fichiers au plus.
public struct Shelf: Codable, Equatable, Sendable {
    public static let capacity = 20

    public private(set) var items: [ShelfItem]

    public init(items: [ShelfItem] = []) {
        self.items = items
    }

    /// Ajoute des fichiers. Un fichier déjà présent remonte en tête au lieu d'être dupliqué.
    /// Renvoie le nombre de fichiers ajoutés ou remontés.
    @discardableResult
    public mutating func add(paths: [String], now: Date) -> Int {
        var added = 0
        for path in paths.reversed() {
            let clean = URL(fileURLWithPath: path).standardizedFileURL.path
            guard !clean.isEmpty, clean != "/" else { continue }
            items.removeAll { $0.path == clean }
            items.insert(ShelfItem(path: clean, addedAt: now), at: 0)
            added += 1
        }
        if items.count > Self.capacity { items.removeLast(items.count - Self.capacity) }
        return added
    }

    public mutating func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    public mutating func removeAll() {
        items.removeAll()
    }

    /// Retire les fichiers qui n'existent plus à leur emplacement. Renvoie vrai si quelque chose a changé.
    @discardableResult
    public mutating func prune(exists: (String) -> Bool) -> Bool {
        let before = items.count
        items.removeAll { !exists($0.path) }
        return items.count != before
    }

    public func encoded() -> Data? {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return try? e.encode(self)
    }

    public static func decode(_ data: Data) -> Shelf {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return (try? d.decode(Shelf.self, from: data)) ?? Shelf()
    }
}
