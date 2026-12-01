import AppKit
import AVFoundation
import IslandCore
import PDFKit
import UniformTypeIdentifiers

/// Conversions faites sur le Mac, avec ses propres outils. Chaque résultat est d'abord écrit dans un dossier
/// temporaire puis déplacé à côté de l'original, sans jamais écraser un fichier : une conversion ratée ne laisse rien.
enum Converter {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Convertit un fichier ; renvoie le ou les fichiers créés (un par page pour un PDF en images).
    static func convert(_ source: URL, to target: Conversion.Target) async throws -> [URL] {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("island-convert-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let produced: [(URL, String?)]
        switch (Conversion.family(ofExtension: source.pathExtension), target) {
        case (.image, .pdf):
            produced = [(try imageToPDF(source, in: tmp), nil)]
        case (.image, _):
            produced = [(try image(source, to: target, in: tmp), nil)]
        case (.pdf, .pdfToPNG), (.pdf, .pdfToJPEG):
            produced = try pdfToImages(source, to: target, in: tmp)
        case (.pdf, .text):
            produced = [(try pdfToText(source, in: tmp), nil)]
        case (.document, .pdf):
            produced = [(try await documentToPDF(source, in: tmp), nil)]
        case (.document, _):
            produced = [(try textutil(source, to: target, in: tmp), nil)]
        case (.video, _), (.audio, _):
            produced = [(try await media(source, to: target, in: tmp), nil)]
        default:
            throw Failure(message: "Conversion impossible pour ce fichier")
        }

        var results: [URL] = []
        for (file, suffix) in produced {
            // moveItem échoue plutôt que d'écraser : si le nom vient d'être pris, on prend le suivant.
            var final = Conversion.outputURL(for: source, target: target, suffix: suffix)
            while (try? FileManager.default.moveItem(at: file, to: final)) == nil {
                guard FileManager.default.fileExists(atPath: final.path) else {
                    throw Failure(message: "Impossible d'écrire à côté de l'original")
                }
                final = Conversion.outputURL(for: source, target: target, suffix: suffix)
            }
            results.append(final)
        }
        return results
    }

    // MARK: Images

    private static func uti(_ target: Conversion.Target) -> UTType {
        switch target {
        case .jpeg, .pdfToJPEG: .jpeg
        case .png, .pdfToPNG: .png
        case .heic: .heic
        case .tiff: .tiff
        default: .png
        }
    }

    private static func image(_ source: URL, to target: Conversion.Target, in dir: URL) throws -> URL {
        guard let src = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(src) > 0 else {
            throw Failure(message: "Image illisible")
        }
        let out = dir.appendingPathComponent("out").appendingPathExtension(target.fileExtension)
        guard let dest = CGImageDestinationCreateWithURL(out as CFURL, uti(target).identifier as CFString, 1, nil) else {
            throw Failure(message: "Format de sortie indisponible")
        }
        // Image et métadonnées (orientation, date, lieu) d'origine ; qualité élevée pour JPEG et HEIC.
        CGImageDestinationAddImageFromSource(dest, src, 0, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Failure(message: "Échec de l'écriture de l'image") }
        return out
    }

    private static func imageToPDF(_ source: URL, in dir: URL) throws -> URL {
        guard let image = NSImage(contentsOf: source), let page = PDFPage(image: image) else {
            throw Failure(message: "Image illisible")
        }
        let doc = PDFDocument()
        doc.insert(page, at: 0)
        let out = dir.appendingPathComponent("out.pdf")
        guard doc.write(to: out) else { throw Failure(message: "Échec de l'écriture du PDF") }
        return out
    }

    // MARK: PDF

    /// Une image par page, à 2× (144 points par pouce) ; « (page 2) » dans le nom s'il y a plusieurs pages.
    private static func pdfToImages(_ source: URL, to target: Conversion.Target, in dir: URL) throws -> [(URL, String?)] {
        guard let doc = PDFDocument(url: source), doc.pageCount > 0 else { throw Failure(message: "PDF illisible") }
        guard doc.pageCount <= 200 else { throw Failure(message: "PDF trop long (200 pages au plus)") }
        var outputs: [(URL, String?)] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let size = CGSize(width: bounds.width * 2, height: bounds.height * 2)
            let image = page.thumbnail(of: size, for: .mediaBox)
            guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
            let out = dir.appendingPathComponent("page-\(i + 1)").appendingPathExtension(target.fileExtension)
            guard let dest = CGImageDestinationCreateWithURL(out as CFURL, uti(target).identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
            if CGImageDestinationFinalize(dest) { outputs.append((out, doc.pageCount > 1 ? "page \(i + 1)" : nil)) }
        }
        guard !outputs.isEmpty else { throw Failure(message: "Aucune page convertie") }
        return outputs
    }

    private static func pdfToText(_ source: URL, in dir: URL) throws -> URL {
        guard let doc = PDFDocument(url: source) else { throw Failure(message: "PDF illisible") }
        let text = doc.string ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw Failure(message: "Ce PDF ne contient pas de texte (scan ?)")
        }
        let out = dir.appendingPathComponent("out.txt")
        try text.write(to: out, atomically: true, encoding: .utf8)
        return out
    }

    // MARK: Documents

    /// Word, RTF, texte, HTML entre eux, avec l'outil `textutil` de macOS.
    private static func textutil(_ source: URL, to target: Conversion.Target, in dir: URL) throws -> URL {
        let format: String
        switch target {
        case .docx: format = "docx"
        case .rtf: format = "rtf"
        case .text: format = "txt"
        case .html: format = "html"
        default: throw Failure(message: "Format non pris en charge")
        }
        let out = dir.appendingPathComponent("out").appendingPathExtension(target.fileExtension)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/textutil")
        p.arguments = ["-convert", format, "-output", out.path, source.path]
        p.standardError = Pipe()
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0, FileManager.default.fileExists(atPath: out.path) else {
            throw Failure(message: "textutil n'a pas pu convertir ce document")
        }
        return out
    }

    /// Document vers PDF : mis en page en A4 et « imprimé » dans un fichier, sans fenêtre.
    @MainActor
    private static func documentToPDF(_ source: URL, in dir: URL) async throws -> URL {
        guard let text = try? NSAttributedString(url: source, options: [:], documentAttributes: nil) else {
            throw Failure(message: "Document illisible")
        }
        let out = dir.appendingPathComponent("out.pdf")
        let info = NSPrintInfo()
        info.paperSize = NSSize(width: 595, height: 842)
        info.topMargin = 56; info.bottomMargin = 56; info.leftMargin = 56; info.rightMargin = 56
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = out
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        view.textStorage?.setAttributedString(text)
        view.isVerticallyResizable = true
        view.textContainer?.widthTracksTextView = true
        view.layoutManager?.ensureLayout(for: view.textContainer!)
        view.sizeToFit()
        let op = NSPrintOperation(view: view, printInfo: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        guard op.run(), FileManager.default.fileExists(atPath: out.path) else {
            throw Failure(message: "Échec de la mise en page du PDF")
        }
        return out
    }

    // MARK: Vidéo et son

    private static func media(_ source: URL, to target: Conversion.Target, in dir: URL) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let out = dir.appendingPathComponent("out").appendingPathExtension(target.fileExtension)
        let type: AVFileType
        var presets: [String]
        switch target {
        case .mp4: type = .mp4; presets = [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality]
        case .mov: type = .mov; presets = [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality]
        case .m4a: type = .m4a; presets = [AVAssetExportPresetAppleM4A]
        default: throw Failure(message: "Format non pris en charge")
        }
        // Le simple changement de conteneur (sans réencoder) est quasi instantané ; sinon on réencode.
        for preset in presets {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            guard session.supportedFileTypes.contains(type) else { continue }
            try? FileManager.default.removeItem(at: out)
            do {
                try await session.export(to: out, as: type)
                return out
            } catch {
                continue
            }
        }
        throw Failure(message: target == .m4a ? "Pas de son à extraire" : "Conversion vidéo impossible")
    }
}
