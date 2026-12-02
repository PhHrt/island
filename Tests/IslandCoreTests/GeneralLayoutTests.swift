import Testing
@testable import IslandCore

@Suite("Disposition du Général")
struct GeneralLayoutTests {
    @Test func standardHasTwoPages() {
        let pages = GeneralLayout.standard.pages()
        #expect(pages.map { $0.map(\.kind) } == [[.music, .today, .reminders], [.sessions, .mac, .shortcuts]])
        #expect(GeneralLayout.standard.hidden.isEmpty)
    }

    @Test func migrationKeepsOrderAndUncheckedContents() {
        let order: [ExpandedSection] = [.agenda, .music, .reminders, .claudeUsage, .flight, .shortcuts, .systemStats, .agents]
        let layout = GeneralLayout.migrated(order: order) { $0 != .systemStats && $0 != .flight }
        #expect(layout.columns.map(\.kind) == [.today, .music, .reminders, .mac, .shortcuts, .sessions])
        #expect(layout.columns[0].contents == [.meeting])
        #expect(layout.columns[3].contents == [.quota])
        #expect(layout.columns.map(\.page) == [0, 0, 0, 0, 1, 1])
    }

    @Test func hideAddAndMove() {
        var l = GeneralLayout.standard
        l.hide(.shortcuts)
        #expect(l.hidden == [.shortcuts])
        l.add(.shortcuts, page: 0)
        #expect(l.pages()[0].map(\.kind) == [.music, .today, .reminders, .shortcuts])
        // Déplacer Mac avant la musique : il passe en page 1, en tête.
        l.move(.mac, before: .music, page: 0)
        #expect(l.pages()[0].map(\.kind) == [.mac, .music, .today, .reminders, .shortcuts])
        // Fin de la page 2.
        l.move(.music, before: nil, page: 1)
        #expect(l.pages()[1].map(\.kind).last == .music)
    }

    @Test func emptyPagesAreSkippedAndRoundTrip() {
        var l = GeneralLayout(columns: [.init(kind: .music, page: 1), .init(kind: .mac, page: 1)])
        #expect(l.pages().count == 1)
        l.update(.mac) { $0.width = .wide; $0.contents = [.cpu] }
        let back = GeneralLayout(serialized: l.serialized)
        #expect(back == l)
        #expect(back?.columns[1].shows(.cpu) == true)
        #expect(back?.columns[1].shows(.quota) == false)
    }

    @Test func pageOneFillsWithPageTwoWhenThereIsRoom() {
        let l = GeneralLayout.standard
        // Sans musique : Aujourd'hui et Rappels laissent de la place, les sessions remontent puis Mac (165 + 20 chacun).
        let noMusic = l.pages(where: { $0.kind != .music }, available: 780)
        #expect(noMusic[0].map(\.kind) == [.today, .reminders, .sessions, .mac])
        #expect(noMusic[1].map(\.kind) == [.shortcuts])
        // Tout visible : la page 1 est déjà pleine (250 + 2 × 165 + 40 = 620, +185 > 780).
        let full = l.pages(available: 780)
        #expect(full[0].map(\.kind) == [.music, .today, .reminders])
        // Sans largeur donnée : les pages telles que réglées.
        #expect(l.pages(where: { $0.kind != .music }).first?.count == 2)
    }
}
