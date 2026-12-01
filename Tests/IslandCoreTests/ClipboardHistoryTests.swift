import Foundation
import Testing
@testable import IslandCore

@Suite("Historique du presse-papiers")
struct ClipboardHistoryTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func text(_ s: String, ago: TimeInterval = 0) -> ClipboardHistory.Item {
        ClipboardHistory.Item(content: .text(s), copiedAt: now.addingTimeInterval(-ago))
    }

    @Test func newestFirstWithoutDuplicates() {
        var h = ClipboardHistory()
        h.add(text("un"))
        h.add(text("deux"))
        h.add(text("un"))
        #expect(h.items.map(\.searchText) == ["un", "deux"])
        h.add(text("   \n"))
        #expect(h.items.count == 2)
    }

    @Test func keepsTwentyAtMostAndCutsHugeTexts() {
        var h = ClipboardHistory()
        for i in 0..<30 { h.add(text("élément \(i)")) }
        #expect(h.items.count == ClipboardHistory.maxItems)
        #expect(h.items.first?.searchText == "élément 29")
        h.add(text(String(repeating: "a", count: ClipboardHistory.maxTextLength + 50)))
        #expect(h.items.first?.searchText.count == ClipboardHistory.maxTextLength)
        h.add(ClipboardHistory.Item(content: .image(Data(count: ClipboardHistory.maxImageBytes + 1), width: 1, height: 1), copiedAt: now))
        #expect(h.items.first?.searchText.hasPrefix("a") == true)
    }

    @Test func searchIgnoresAccentsAndCase() {
        var h = ClipboardHistory()
        h.add(text("Réunion ARY jeudi"))
        h.add(text("code wifi 1234"))
        #expect(h.search("reunion").map(\.searchText) == ["Réunion ARY jeudi"])
        #expect(h.search("WIFI").count == 1)
        #expect(h.search("").count == 2)
    }

    @Test func passwordsAreNeverKept() {
        #expect(ClipboardHistory.shouldIgnore(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"], sourceBundleID: nil))
        #expect(ClipboardHistory.shouldIgnore(types: ["public.utf8-plain-text"], sourceBundleID: "com.1password.1password"))
        #expect(!ClipboardHistory.shouldIgnore(types: ["public.utf8-plain-text"], sourceBundleID: "com.apple.Safari"))
    }

    @Test func previewsAndAges() {
        #expect(text("ligne 1\n\n  ligne 2 ").preview == "ligne 1 ⏎ ligne 2")
        let files = ClipboardHistory.Item(content: .files(["/a/Rapport.pdf", "/b/photo.heic"]), copiedAt: now)
        #expect(files.preview == "Rapport.pdf, photo.heic")
        #expect(ClipboardHistory.ageLabel(now.addingTimeInterval(-30), now: now) == "à l'instant")
        #expect(ClipboardHistory.ageLabel(now.addingTimeInterval(-300), now: now) == "il y a 5 min")
        #expect(ClipboardHistory.ageLabel(now.addingTimeInterval(-7200), now: now) == "il y a 2 h")
    }
}
