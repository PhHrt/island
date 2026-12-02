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

    // Hauteurs de l'île de Paul : musique 100, Aujourd'hui 55 (une réunion), Agents 47 (une session), Mac 81.
    func paulHeight(_ c: GeneralLayout.Column) -> Double {
        switch c.kind {
        case .music: 100
        case .today: 55
        case .sessions: 47
        case .mac: 81
        case .reminders: 69
        case .shortcuts: 108
        }
    }

    var paulLayout: GeneralLayout {
        GeneralLayout(columns: [.init(kind: .music), .init(kind: .today), .init(kind: .sessions), .init(kind: .mac),
                                .init(kind: .shortcuts, page: 1)])
    }

    @Test func crowdedPageStacksTheTwoLightestColumns() {
        // Musique large (300) + 3 × 165 + 3 × 20 = 855 > 760 : Aujourd'hui et Agents (55 + 12 + 47 = 114) s'empilent.
        let pages = paulLayout.slots(available: 760, height: paulHeight)
        #expect(pages[0].map { $0.columns.map(\.kind) } == [[.music], [.today, .sessions], [.mac]])
        #expect(pages[0][1].isStacked)
        // Raccourcis (165 + 20) ne tient pas à côté (670 + 185 > 760) et est trop haut pour s'empiler : page 2.
        #expect(pages[1].map { $0.columns.map(\.kind) } == [[.shortcuts]])
    }

    @Test func lightColumnsStackEvenWithRoom() {
        // Île la plus petite possible : même avec de la place, Aujourd'hui et Agents s'empilent ;
        // Raccourcis (108) est trop haut pour s'empiler et remonte à côté (670 + 185 ≤ 1060).
        let pages = paulLayout.slots(available: 1060, height: paulHeight)
        #expect(pages[0].map { $0.columns.map(\.kind) } == [[.music], [.today, .sessions], [.mac], [.shortcuts]])
        #expect(pages.count == 1)
    }

    @Test func musicNeverStacksAndTallPairsDont() {
        let tall = GeneralLayout(columns: [.init(kind: .music), .init(kind: .shortcuts), .init(kind: .mac), .init(kind: .reminders)])
        // 300 + 3 × 165 + 60 = 855 > 700, mais toute paire dépasse 120 (69 + 12 + 81 = 162) : rien ne s'empile.
        let pages = tall.slots(available: 700, height: paulHeight)
        #expect(pages[0].allSatisfy { !$0.isStacked })
    }

    @Test func pageTwoColumnCanStackOntoALightOne() {
        // Page 1 tient (300 + 165 + 165 + 40 = 670), Agents en page 2 ne tient pas à côté (670 + 185 > 700)
        // mais s'empile sous Aujourd'hui (55 + 12 + 47 ≤ 120).
        let l = GeneralLayout(columns: [.init(kind: .music), .init(kind: .today), .init(kind: .mac),
                                        .init(kind: .sessions, page: 1), .init(kind: .shortcuts, page: 1)])
        let pages = l.slots(available: 700, height: paulHeight)
        #expect(pages[0].map { $0.columns.map(\.kind) } == [[.music], [.today, .sessions], [.mac]])
        #expect(pages[1].map { $0.columns.map(\.kind) } == [[.shortcuts]])
    }

    @Test func networkQualityFromSignal() {
        #expect(NetworkQuality(connected: true, wired: false, rssi: -54) == .excellent)
        #expect(NetworkQuality(connected: true, wired: false, rssi: -65) == .good)
        #expect(NetworkQuality(connected: true, wired: false, rssi: -72) == .fair)
        #expect(NetworkQuality(connected: true, wired: false, rssi: -82) == .poor)
        #expect(NetworkQuality(connected: true, wired: true, rssi: 0) == .wired)
        #expect(NetworkQuality(connected: false, wired: false, rssi: -50) == .offline)
        #expect(NetworkQuality(connected: true, wired: false, rssi: 0) == .good)
    }
}
