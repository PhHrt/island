import Foundation
import Testing
@testable import IslandCore

@Suite("Étagère")
struct ShelfTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func addsNewestFirstKeepingDropOrder() {
        var s = Shelf()
        s.add(paths: ["/tmp/a.pdf", "/tmp/b.png"], now: now)
        s.add(paths: ["/tmp/c.txt"], now: now)
        #expect(s.items.map(\.name) == ["c.txt", "a.pdf", "b.png"])
    }

    @Test func duplicateMovesToFront() {
        var s = Shelf()
        s.add(paths: ["/tmp/a.pdf", "/tmp/b.png"], now: now)
        s.add(paths: ["/tmp/../tmp/b.png"], now: now)
        #expect(s.items.map(\.name) == ["b.png", "a.pdf"])
    }

    @Test func ignoresRootAndCapsCapacity() {
        var s = Shelf()
        #expect(s.add(paths: ["/"], now: now) == 0)
        s.add(paths: (0..<25).map { "/tmp/f\($0)" }, now: now)
        #expect(s.items.count == Shelf.capacity)
        #expect(s.items.first?.name == "f0")
    }

    @Test func prunesMissingFiles() {
        var s = Shelf()
        s.add(paths: ["/tmp/garde", "/tmp/disparu"], now: now)
        #expect(s.prune { $0 != "/tmp/disparu" })
        #expect(s.items.map(\.name) == ["garde"])
        #expect(!s.prune { _ in true })
    }

    @Test func removeAndRoundTrip() throws {
        var s = Shelf()
        s.add(paths: ["/tmp/a", "/tmp/b"], now: now)
        s.remove(id: s.items[0].id)
        let back = Shelf.decode(try #require(s.encoded()))
        #expect(back == s)
        #expect(Shelf.decode(Data("pas du json".utf8)).items.isEmpty)
    }
}
