import Testing
@testable import IslandCore

@Suite("Île large en pages")
struct IslandPagesTests {
    @Test func blocksBecomeColumnsInTheChosenOrder() {
        let order: [ExpandedSection] = [.agenda, .music, .flight, .reminders, .shelf, .agents, .systemStats, .claudeUsage, .shortcuts]
        let all = IslandPages.columns(order: order) { _ in true }
        #expect(all == [.today, .music, .reminders, .sessions, .mac, .shortcuts])
        // Seul le vol est visible : la colonne « Aujourd'hui » existe quand même.
        let some = IslandPages.columns(order: order) { $0 == .flight || $0 == .claudeUsage }
        #expect(some == [.today, .mac])
    }

    @Test func columnsThatDoNotFitGoToANextPage() {
        let cols: [GeneralColumn] = [.music, .today, .reminders, .mac, .shortcuts]
        // 260 + 3 × (20 + 150) = 770 : quatre colonnes sur un grand écran, la cinquième passe à la suite.
        #expect(IslandPages.chunk(cols, available: 860) == [[.music, .today, .reminders, .mac], [.shortcuts]])
        #expect(IslandPages.chunk(cols, available: 680) == [[.music, .today, .reminders], [.mac, .shortcuts]])
        #expect(IslandPages.chunk([], available: 680).isEmpty)
        // Une colonne trop large pour la page y va quand même, seule.
        #expect(IslandPages.chunk([.music], available: 100) == [[.music]])
    }

    @Test func contextPagesComeAfterGeneral() {
        #expect(IslandPages.pages(generalCount: 1, claudeWaiting: false, hasFiles: false, hasAgents: false) == [.general(0)])
        #expect(IslandPages.pages(generalCount: 2, claudeWaiting: true, hasFiles: true, hasAgents: true)
                == [.general(0), .general(1), .claude, .files, .agents])
        #expect(IslandPages.pages(generalCount: 0, claudeWaiting: false, hasFiles: false, hasAgents: true) == [.general(0), .agents])
    }

    @Test func navigationStopsAtTheEnds() {
        let pages: [IslandPage] = [.general(0), .claude, .files]
        #expect(IslandPages.neighbor(of: .general(0), step: 1, in: pages) == .claude)
        #expect(IslandPages.neighbor(of: .files, step: 1, in: pages) == .files)
        #expect(IslandPages.neighbor(of: .general(0), step: -1, in: pages) == .general(0))
        // La page Claude a disparu (réponse donnée) : retour à la première.
        #expect(IslandPages.resolve(.claude, in: [.general(0), .files]) == .general(0))
        #expect(IslandPages.resolve(.files, in: [.general(0), .files]) == .files)
    }

    @Test func widthFollowsTheScreen() {
        #expect(IslandPages.width(forScreenWidth: 1512) == 832)
        #expect(IslandPages.width(forScreenWidth: 1280) == 780)
        #expect(IslandPages.width(forScreenWidth: 2560) == 1040)
    }
}
