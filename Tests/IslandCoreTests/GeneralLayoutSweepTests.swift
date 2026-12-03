import Testing
@testable import IslandCore

/// Passe la règle d'empilement sur des milliers de dispositions : colonnes présentes, page, largeur réglée,
/// hauteur de chaque colonne et largeur de l'île tirées au hasard (graine fixe, donc toujours les mêmes cas).
@Suite("Disposition du Général : toutes les combinaisons")
struct GeneralLayoutSweepTests {
    /// Générateur déterministe (xorshift) : les cas sont reproductibles.
    struct Rng {
        var state: UInt64
        mutating func next(_ n: Int) -> Int {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return Int(state % UInt64(n))
        }
    }

    static let heights: [Double] = [30, 47, 55, 69, 73, 81, 100, 108, 129, 150]
    static let availables: [Double] = [450, 520, 600, 680, 760, 900, 1000]
    static let widths: [GeneralLayout.Width] = [.narrow, .normal, .wide]

    @Test func invariantsHoldForEveryCombination() {
        var rng = Rng(state: 0x9E3779B97F4A7C15)
        let kinds = GeneralColumn.allCases
        var checked = 0
        for mask in 1..<(1 << kinds.count) {
            for _ in 0..<60 {
                var columns: [GeneralLayout.Column] = []
                var height: [GeneralColumn: Double] = [:]
                for (i, kind) in kinds.enumerated() where mask & (1 << i) != 0 {
                    columns.append(.init(kind: kind, width: Self.widths[rng.next(3)], page: rng.next(2)))
                    height[kind] = Self.heights[rng.next(Self.heights.count)]
                }
                columns.shuffle(using: &rng)
                let available = Self.availables[rng.next(Self.availables.count)]
                let layout = GeneralLayout(columns: columns)
                let pages = layout.slots(available: available, height: { height[$0.kind]! })
                check(layout, pages, available: available, height: { height[$0.kind]! })
                checked += 1
            }
        }
        #expect(checked == 63 * 60)
    }

    func check(_ layout: GeneralLayout, _ pages: [[GeneralLayout.Slot]], available: Double, height: (GeneralLayout.Column) -> Double) {
        let spacing = IslandPages.columnSpacing
        let placed = pages.flatMap { $0.flatMap(\.columns) }
        // Chaque colonne une et une seule fois, aucune page vide.
        let placedKinds: [String] = placed.map(\.kind.rawValue).sorted()
        let expectedKinds: [String] = layout.columns.map(\.kind.rawValue).sorted()
        #expect(placedKinds == expectedKinds)
        #expect(pages.allSatisfy { !$0.isEmpty })
        for page in pages {
            let tallestSingle = page.flatMap(\.columns).map(height).max() ?? 0
            for slot in page {
                // Deux colonnes au plus, jamais la musique dans une pile.
                #expect(slot.columns.count <= 2)
                if slot.isStacked {
                    #expect(!slot.columns.contains { $0.kind == .music })
                    // Une pile ne dépasse ni 120 points ni la colonne seule la plus haute de la page.
                    let h: Double = slot.columns.map(height).reduce(0, +) + GeneralLayout.stackGap
                    let cap: Double = max(GeneralLayout.stackMinLimit, tallestSingle)
                    #expect(h <= cap)
                }
            }
        }
        // Aucune page plus large que l'île, sauf une page d'une seule place.
        func used(_ page: [GeneralLayout.Slot]) -> Double {
            page.reduce(0) { $0 + $1.points } + spacing * Double(max(page.count - 1, 0))
        }
        for page in pages where page.count > 1 {
            let w: Double = used(page)
            #expect(w <= available)
        }
        // Une colonne réglée en page 1 ne la quitte que si elle n'y tenait pas.
        let firstPage = Set(layout.columns.map(\.page)).min()
        let userFirst = layout.columns.filter { $0.page == firstPage }
        if let page = pages.first {
            let onFirst = page.flatMap(\.columns)
            if let leaver = userFirst.first(where: { c in !onFirst.contains(c) }) {
                let tried = GeneralLayout.pack(onFirst + [leaver], height: height)
                let w: Double = GeneralLayout.width(of: tried)
                #expect(w > available)
            }
        }
    }
}

extension GeneralLayoutSweepTests.Rng: RandomNumberGenerator {
    mutating func next() -> UInt64 { _ = next(Int.max); return state }
}
