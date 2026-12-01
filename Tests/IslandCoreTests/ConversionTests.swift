import Foundation
import Testing
@testable import IslandCore

@Suite("Roue de conversion")
struct ConversionTests {
    @Test func targetsDependOnTheFileAndSkipItsOwnFormat() {
        #expect(Conversion.targets(forExtension: "HEIC") == [.jpeg, .png, .pdf, .tiff])
        #expect(Conversion.targets(forExtension: "jpg") == [.png, .heic, .pdf, .tiff])
        #expect(Conversion.targets(forExtension: "pdf") == [.pdfToPNG, .pdfToJPEG, .text])
        #expect(Conversion.targets(forExtension: "docx") == [.pdf, .rtf, .text, .html])
        #expect(Conversion.targets(forExtension: "mov") == [.mp4, .m4a])
        #expect(Conversion.targets(forExtension: "m4a").isEmpty)
        #expect(Conversion.targets(forExtension: "zip").isEmpty)
    }

    @Test func severalFilesKeepOnlyCommonTargets() {
        #expect(Conversion.targets(forExtensions: ["heic", "png"]) == [.jpeg, .pdf, .tiff])
        #expect(Conversion.targets(forExtensions: ["heic", "docx"]) == [.pdf])
        #expect(Conversion.targets(forExtensions: []).isEmpty)
    }

    @Test func outputGoesNextToTheOriginalWithoutOverwriting() {
        let src = URL(fileURLWithPath: "/Users/x/Desktop/IMG_2041.heic")
        let taken: Set<String> = ["/Users/x/Desktop/IMG_2041.jpg", "/Users/x/Desktop/IMG_2041 2.jpg"]
        let out = Conversion.outputURL(for: src, target: .jpeg) { taken.contains($0.path) }
        #expect(out.path == "/Users/x/Desktop/IMG_2041 3.jpg")
        let page = Conversion.outputURL(for: URL(fileURLWithPath: "/d/Cours.pdf"), target: .pdfToPNG, suffix: "page 1") { _ in false }
        #expect(page.lastPathComponent == "Cours (page 1).png")
    }

    @Test func sliceUnderThePointer() {
        // 4 parts : haut, droite, bas, gauche.
        #expect(Conversion.slice(dx: 0, dy: -80, count: 4) == 0)
        #expect(Conversion.slice(dx: 80, dy: 0, count: 4) == 1)
        #expect(Conversion.slice(dx: 0, dy: 80, count: 4) == 2)
        #expect(Conversion.slice(dx: -80, dy: 0, count: 4) == 3)
        // Au centre : annuler ; trop loin : rien.
        #expect(Conversion.slice(dx: 5, dy: 5, count: 4) == nil)
        #expect(Conversion.slice(dx: 400, dy: 0, count: 4) == nil)
        // Juste à gauche du haut reste la part du haut.
        #expect(Conversion.slice(dx: -20, dy: -80, count: 4) == 0)
    }
}
