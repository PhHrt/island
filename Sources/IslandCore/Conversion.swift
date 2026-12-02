import Foundation

/// Ce que la roue de conversion propose pour des fichiers, et où ranger le résultat.
/// Uniquement ce que macOS sait faire seul (ImageIO, PDFKit, textutil, AVFoundation) : rien ne part sur Internet.
public enum Conversion {
    public enum Family: Equatable, Sendable {
        case image, pdf, document, video, audio
    }

    public enum Target: String, CaseIterable, Equatable, Sendable, Identifiable {
        case jpeg, png, heic, tiff, pdf
        case pdfToPNG, pdfToJPEG, text
        case docx, rtf, html
        case mp4, mov, m4a

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .jpeg, .pdfToJPEG: "JPEG"
            case .png, .pdfToPNG: "PNG"
            case .heic: "HEIC"
            case .tiff: "TIFF"
            case .pdf: "PDF"
            case .text: String(localized: "Texte")
            case .docx: "Word"
            case .rtf: "RTF"
            case .html: "HTML"
            case .mp4: "MP4"
            case .mov: "MOV"
            case .m4a: String(localized: "Son (M4A)")
            }
        }

        public var symbol: String {
            switch self {
            case .jpeg, .png, .heic, .tiff, .pdfToPNG, .pdfToJPEG: "photo"
            case .pdf: "doc.richtext"
            case .text: "text.alignleft"
            case .docx, .rtf: "doc.text"
            case .html: "chevron.left.forwardslash.chevron.right"
            case .mp4, .mov: "film"
            case .m4a: "waveform"
            }
        }

        /// Extension du fichier produit.
        public var fileExtension: String {
            switch self {
            case .jpeg, .pdfToJPEG: "jpg"
            case .png, .pdfToPNG: "png"
            case .heic: "heic"
            case .tiff: "tiff"
            case .pdf: "pdf"
            case .text: "txt"
            case .docx: "docx"
            case .rtf: "rtf"
            case .html: "html"
            case .mp4: "mp4"
            case .mov: "mov"
            case .m4a: "m4a"
            }
        }
    }

    public static func family(ofExtension ext: String) -> Family? {
        switch ext.lowercased() {
        case "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp", "avif": .image
        case "pdf": .pdf
        case "doc", "docx", "rtf", "rtfd", "txt", "text", "md", "html", "htm", "odt", "webarchive": .document
        case "mov", "mp4", "m4v": .video
        case "m4a", "mp3", "wav", "aif", "aiff", "caf", "aac", "flac": .audio
        default: nil
        }
    }

    /// Formats proposés pour un fichier, sans son propre format.
    public static func targets(forExtension ext: String) -> [Target] {
        let e = ext.lowercased()
        switch family(ofExtension: e) {
        case .image:
            let all: [Target] = [.jpeg, .png, .heic, .pdf, .tiff]
            return all.filter { !sameFormat($0, e) }
        case .pdf: return [.pdfToPNG, .pdfToJPEG, .text]
        case .document:
            let all: [Target] = [.pdf, .docx, .rtf, .text, .html]
            return all.filter { !sameFormat($0, e) }
        case .video:
            let all: [Target] = [.mp4, .mov, .m4a]
            return all.filter { !sameFormat($0, e) }
        case .audio:
            return e == "m4a" ? [] : [.m4a]
        case nil:
            return []
        }
    }

    /// Formats communs à plusieurs fichiers (la roue ne propose que ce qui marche pour tous).
    public static func targets(forExtensions exts: [String]) -> [Target] {
        guard let first = exts.first else { return [] }
        var common = targets(forExtension: first)
        for e in exts.dropFirst() {
            let t = Set(targets(forExtension: e))
            common = common.filter(t.contains)
        }
        return common
    }

    static func sameFormat(_ target: Target, _ ext: String) -> Bool {
        switch (target, ext) {
        case (.jpeg, "jpg"), (.jpeg, "jpeg"), (.png, "png"), (.heic, "heic"), (.heic, "heif"),
             (.tiff, "tif"), (.tiff, "tiff"), (.docx, "docx"), (.rtf, "rtf"), (.text, "txt"), (.text, "text"),
             (.html, "html"), (.html, "htm"), (.mp4, "mp4"), (.mov, "mov"): true
        default: false
        }
    }

    /// Fichier de sortie à côté de l'original, nommé comme le Finder : « photo.jpg », sinon « photo 2.jpg »…
    /// Jamais l'original, jamais un fichier existant.
    public static func outputURL(for source: URL, target: Target, suffix: String? = nil,
                                 exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        let dir = source.deletingLastPathComponent()
        let stem = source.deletingPathExtension().lastPathComponent + (suffix.map { " (\($0))" } ?? "")
        var candidate = dir.appendingPathComponent(stem).appendingPathExtension(target.fileExtension)
        var n = 2
        while exists(candidate) || candidate.standardizedFileURL == source.standardizedFileURL {
            candidate = dir.appendingPathComponent("\(stem) \(n)").appendingPathExtension(target.fileExtension)
            n += 1
        }
        return candidate
    }

    // MARK: Roue

    /// Rayon intérieur (zone d'annulation) et extérieur de la roue, en points.
    public static let wheelInner: Double = 42
    public static let wheelOuter: Double = 118

    /// Part survolée : la première part est centrée en haut, puis dans le sens des aiguilles d'une montre.
    /// `dx`, `dy` : position du pointeur par rapport au centre (y vers le bas). nil au centre ou hors de la roue.
    public static func slice(dx: Double, dy: Double, count: Int) -> Int? {
        guard count > 0 else { return nil }
        let r = (dx * dx + dy * dy).squareRoot()
        guard r >= wheelInner, r <= wheelOuter + 24 else { return nil }
        // Angle depuis le haut, dans le sens horaire, de 0 à 2π.
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let width = 2 * Double.pi / Double(count)
        return Int((angle + width / 2) / width) % count
    }

    /// Angle (radians, depuis le haut, sens horaire) du milieu d'une part.
    public static func sliceCenterAngle(_ index: Int, count: Int) -> Double {
        2 * .pi / Double(count) * Double(index)
    }
}
